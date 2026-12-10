import 'dart:async';

import 'package:cobi_paint_mobile/services/purchase_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A store that delivers whatever the test tells it to.
class _FakeStore extends InAppPurchasePlatform {
  final controller = StreamController<List<PurchaseDetails>>.broadcast();
  final completed = <String>[];
  bool available = true;
  bool throws = false;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => controller.stream;

  @override
  Future<bool> isAvailable() async {
    if (throws) throw Exception('storekit_no_response');
    return available;
  }

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) async => ProductDetailsResponse(
        productDetails: [
          for (final id in identifiers)
            ProductDetails(id: id, title: 'Full', description: 'All pages', price: '₺199,99', rawPrice: 199.99, currencyCode: 'TRY'),
        ],
        notFoundIDs: const [],
      );

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    deliver(purchaseParam.productDetails.id, PurchaseStatus.purchased);
    return true;
  }

  /// What a restore finds; Google Play's restore marks all of it restored.
  List<PurchaseDetails> Function()? owned;
  int restores = 0;

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restores++;
    final found = owned;
    if (found != null) {
      controller.add(found());
      return;
    }
    deliver(PurchaseService.productId, PurchaseStatus.restored);
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed.add(purchase.productID);
  }

  void deliver(String productId, PurchaseStatus status) {
    controller.add([
      PurchaseDetails(
        productID: productId,
        verificationData: PurchaseVerificationData(localVerificationData: '', serverVerificationData: '', source: 'test'),
        transactionDate: '0',
        status: status,
      )..pendingCompletePurchase = true,
    ]);
  }
}

/// A Google Play purchase as the Android plugin's restore delivers it.
GooglePlayPurchaseDetails _playPurchase(PurchaseStateWrapper state) {
  final details = GooglePlayPurchaseDetails.fromPurchase(PurchaseWrapper(
    orderId: 'GPA.1',
    packageName: 'com.cobi.paint.cobi_paint_mobile',
    purchaseTime: 0,
    purchaseToken: 'token',
    signature: 'signature',
    products: const [PurchaseService.productId],
    isAutoRenewing: false,
    originalJson: '{}',
    isAcknowledged: state == PurchaseStateWrapper.purchased,
    purchaseState: state,
  )).single;
  return details..status = PurchaseStatus.restored;
}

void main() {
  late _FakeStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = _FakeStore();
    PurchaseService.debugPlatform = store;
    await PurchaseService().reset();
  });

  tearDown(() async {
    await PurchaseService().reset();
    await store.controller.close();
  });

  test('the service stays off without the build flag', () {
    // This test binary is built without --dart-define=COBI_IAP=true.
    expect(PurchaseService.enabled, isFalse);
  });

  test('a delivered purchase unlocks, is saved and is completed', () async {
    final service = PurchaseService();
    await service.init();
    await service.listenForTesting();

    store.deliver(PurchaseService.productId, PurchaseStatus.purchased);
    await pumpEventQueue();

    expect(service.isFull.value, isTrue);
    expect(store.completed, [PurchaseService.productId]);
    expect((await SharedPreferences.getInstance()).getBool('full_version'), isTrue);
  });

  test('a restored purchase unlocks too; a pending one only waits', () async {
    final service = PurchaseService();
    await service.listenForTesting();

    store.deliver(PurchaseService.productId, PurchaseStatus.pending);
    await pumpEventQueue();
    expect(service.pending.value, isTrue);
    expect(service.isFull.value, isFalse);

    store.deliver(PurchaseService.productId, PurchaseStatus.restored);
    await pumpEventQueue();
    expect(service.isFull.value, isTrue);
    expect(service.pending.value, isFalse);
  });

  test('another product or an error changes nothing but is completed', () async {
    final service = PurchaseService();
    await service.listenForTesting();

    store.deliver('something.else', PurchaseStatus.purchased);
    store.deliver(PurchaseService.productId, PurchaseStatus.error);
    await pumpEventQueue();

    expect(service.isFull.value, isFalse);
    expect(store.completed, ['something.else', PurchaseService.productId]);
  });

  group('Google Play', () {
    test('a restored purchase whose payment has not cleared only waits', () async {
      store.owned = () => [_playPurchase(PurchaseStateWrapper.pending)];
      final service = PurchaseService();
      await service.listenForTesting();
      await service.restore();
      await pumpEventQueue();
      expect(service.isFull.value, isFalse, reason: 'unpaid: no pages yet');
      expect(service.pending.value, isTrue);
      expect((await SharedPreferences.getInstance()).getBool('full_version'), isNull);

      store.owned = () => [_playPurchase(PurchaseStateWrapper.purchased)];
      await service.restore();
      await pumpEventQueue();
      expect(service.isFull.value, isTrue, reason: 'paid: unlocked');
      expect(service.pending.value, isFalse);
    });

    test('the app asks Play for its purchases once at launch, on Android only', () async {
      store.owned = () => [_playPurchase(PurchaseStateWrapper.purchased)];
      final service = PurchaseService();
      await service.listenForTesting(readSaved: true, askPlay: true);
      await pumpEventQueue();
      expect(store.restores, 1);
      expect(service.isFull.value, isTrue, reason: 'paid while the app was closed');
      await service.listenForTesting(readSaved: true, askPlay: true);
      expect(store.restores, 1, reason: 'once per launch');

      await service.reset();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await service.listenForTesting(readSaved: true, askPlay: true);
      await pumpEventQueue();
      expect(store.restores, 1, reason: 'the App Store delivers by itself; a restore could ask for a sign-in');
      debugDefaultTargetPlatformOverride = null;
    });
  });

  test('the product comes with its store price; a store that fails or throws gives none', () async {
    final service = PurchaseService();
    expect((await service.queryProduct())?.price, '₺199,99');
    store.available = false;
    expect(await service.queryProduct(), isNull);
    store
      ..available = true
      ..throws = true;
    expect(await service.queryProduct(), isNull, reason: 'the screen then offers Try again');
  });

  test('the saved entitlement survives a restart', () async {
    SharedPreferences.setMockInitialValues({'full_version': true});
    final service = PurchaseService();
    await service.listenForTesting(readSaved: true);
    expect(service.isFull.value, isTrue);
  });

  group('a device that used the app before the purchase existed', () {
    test('keeps every page: anything stored by an earlier version unlocks it', () async {
      SharedPreferences.setMockInitialValues({'saved_artworks': '[]', 'user_settings': '{}'});
      await PurchaseService.grantEarlierUsers();
      final service = PurchaseService();
      await service.listenForTesting(readSaved: true);
      expect(service.isFull.value, isTrue);
    });

    test('a new install, with nothing stored, gets the free pages only', () async {
      await PurchaseService.grantEarlierUsers();
      final service = PurchaseService();
      await service.listenForTesting(readSaved: true);
      expect(service.isFull.value, isFalse);
      expect((await SharedPreferences.getInstance()).getBool('full_version_earlier_user'), isFalse);
    });

    test('a new install does not become an earlier user once it has stored settings', () async {
      await PurchaseService.grantEarlierUsers(); // first launch of a new install
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_settings', '{}'); // the child uses the app

      await PurchaseService.grantEarlierUsers(); // next launch
      final service = PurchaseService();
      await service.listenForTesting(readSaved: true);
      expect(service.isFull.value, isFalse);
    });

    test('a bought Full Version alone does not count as earlier use', () async {
      SharedPreferences.setMockInitialValues({'full_version': true});
      await PurchaseService.grantEarlierUsers();
      expect((await SharedPreferences.getInstance()).getBool('full_version_earlier_user'), isFalse);
    });
  });
}
