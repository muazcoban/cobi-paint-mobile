import 'package:flutter/widgets.dart';

/// Closes the grown-up area when the app goes to the background (bug sweep
/// E6, App Review 1.3): the gate is passed for one visit, and a child who
/// picks the device up later must not find the store link, the purchase,
/// the language or the mode open. The App Store payment sheet and the
/// rating sheet only make the app inactive, so they keep the area open.
class GrownUpAreaGuard extends StatefulWidget {
  const GrownUpAreaGuard({super.key, required this.child});

  final Widget child;

  @override
  State<GrownUpAreaGuard> createState() => _GrownUpAreaGuardState();
}

class _GrownUpAreaGuardState extends State<GrownUpAreaGuard> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _close);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Pops this route and everything opened from it (the Full Version and
  /// privacy screens, a dialog), back to the screen the gate was opened on.
  void _close() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((r) => r == route);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
