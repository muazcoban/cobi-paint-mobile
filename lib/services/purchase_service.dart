import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The one-time Full Version unlock (a non-consumable product). Everything
/// commercial lives here and in FullVersionScreen, both behind the parental
/// gate; the child's screens never change with the purchase state.
///
/// Off unless the app is built with `--dart-define=COBI_IAP=true`, so a
/// build without store products keeps every page free. The store products
/// (id [productId]) must exist in App Store Connect and Play Console first.
class PurchaseService {
  PurchaseService._();

  static final PurchaseService _instance = PurchaseService._();

  factory PurchaseService() => _instance;

  static const bool enabled = bool.fromEnvironment('COBI_IAP');
  static const String productId = 'com.cobi.paint.full';
  static const String _prefsKey = 'full_version';

  /// True when this device used the app before the purchase existed; false
  /// when the check found a new install. Absent until the check has run.
  static const String _earlierUserKey = 'full_version_earlier_user';

  /// Gives the Full Version to a device that used the app before the
  /// purchase existed: up to 2.3.0 every page was free, and an update must
  /// not take pages away from a child (decided 24 November 2026).
  ///
  /// Call it before anything in this launch writes preferences, so any key
  /// already stored was written by an earlier launch, that is by an earlier
  /// version. The answer is stored on the first run, so a new install that
  /// stores settings later never counts as an earlier user.
  static Future<void> grantEarlierUsers() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_earlierUserKey)) return;
    final earlier = prefs.getKeys().any((key) => key != _prefsKey);
    await prefs.setBool(_earlierUserKey, earlier);
  }

  /// True once the unlock was bought or restored on this device.
  final ValueNotifier<bool> isFull = ValueNotifier<bool>(false);

  /// A purchase waiting for a grown-up's approval (Ask to Buy); the app
  /// waits quietly and unlocks when the approval arrives.
  final ValueNotifier<bool> pending = ValueNotifier<bool>(false);

  StreamSubscription<List<PurchaseDetails>>? _subscription;

  /// A fake store for tests; the real platform needs a device.
  @visibleForTesting
  static InAppPurchasePlatform? debugPlatform;

  InAppPurchasePlatform get _store {
    final fake = debugPlatform;
    if (fake != null) return fake;
    InAppPurchase.instance; // registers this OS's store plugin once
    return InAppPurchasePlatform.instance;
  }

  /// Reads the saved entitlement and starts listening for deliveries. Call
  /// before runApp so a purchase finished while the app was closed lands.
  Future<void> init() => enabled ? _start(readSaved: true, askPlay: true) : Future<void>.value();

  /// Same as [init] without the build flag, for tests with a fake store.
  @visibleForTesting
  Future<void> listenForTesting({bool readSaved = false, bool askPlay = false}) =>
      _start(readSaved: readSaved, askPlay: askPlay);

  Future<void> _start({required bool readSaved, required bool askPlay}) async {
    if (readSaved) {
      final prefs = await SharedPreferences.getInstance();
      isFull.value = (prefs.getBool(_prefsKey) ?? false) || (prefs.getBool(_earlierUserKey) ?? false);
    }
    final first = _subscription == null;
    _subscription ??= _store.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) => debugPrint('Purchase stream error: $e'),
    );
    // Google Play only hands over purchases when asked: one paid while the
    // app was closed, or approved later, would wait for a grown-up to press
    // Restore, and Play refunds a purchase left unacknowledged for 3 days.
    // The App Store delivers those by itself (bug sweep E2, 10 Dec 2026).
    if (first && askPlay && defaultTargetPlatform == TargetPlatform.android) unawaited(_quietRestore());
  }

  Future<void> _quietRestore() async {
    try {
      await _store.restorePurchases();
    } catch (e) {
      debugPrint('Quiet restore failed: $e');
    }
  }

  /// Google Play's restore reports every purchase it finds as restored,
  /// also one whose payment has not cleared (a cash or bank payment still
  /// open): only a paid one unlocks (bug sweep E1, 10 Dec 2026).
  static bool _paid(PurchaseDetails purchase) =>
      purchase is! GooglePlayPurchaseDetails ||
      purchase.billingClientPurchase.purchaseState == PurchaseStateWrapper.purchased;

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.productID == productId) {
        switch (purchase.status) {
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            if (!_paid(purchase)) {
              pending.value = true;
              break;
            }
            await _grant();
            pending.value = false;
          case PurchaseStatus.pending:
            pending.value = true;
          case PurchaseStatus.error:
          case PurchaseStatus.canceled:
            pending.value = false;
        }
      }
      if (purchase.pendingCompletePurchase) await _store.completePurchase(purchase);
    }
  }

  Future<void> _grant() async {
    isFull.value = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, true);
  }

  /// The product with its localised store price, or null when the store is
  /// unreachable or the product is not set up yet.
  Future<ProductDetails?> loadProduct() async => enabled ? queryProduct() : null;

  /// [loadProduct] without the build flag, for tests with a fake store. A
  /// store that throws (no network on a first launch, StoreKit timing out)
  /// counts as unreachable, so the screen offers to try again instead of
  /// waiting for ever (D2, 10 Dec 2026).
  @visibleForTesting
  Future<ProductDetails?> queryProduct() async {
    try {
      if (!await _store.isAvailable()) return null;
      final response = await _store.queryProductDetails({productId});
      return response.productDetails.isEmpty ? null : response.productDetails.first;
    } catch (e) {
      debugPrint('Product query failed: $e');
      return null;
    }
  }

  Future<bool> buy(ProductDetails product) =>
      _store.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product));

  Future<void> restore() => _store.restorePurchases();

  @visibleForTesting
  Future<void> reset() async {
    await _subscription?.cancel();
    _subscription = null;
    isFull.value = false;
    pending.value = false;
  }
}
