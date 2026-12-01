import 'package:flutter/material.dart';

import '../home_screen.dart';
import '../system_guard.dart';

/// Shared safety behaviour for every game board screen.
///
/// Two behaviours used to live directly inside the 2048 board state and are now
/// reused by all games:
///
///  * the back guard: a UI or system back press must never leave an empty black
///    window behind. When there is nothing to pop we swap the current route for
///    the home screen instead.
///  * the secure-window release: the native secure flag is dropped a moment
///    after the screen is really in front again (both on first build and every
///    time the app returns to the foreground).
///
/// Apply it on a [State] that also mixes in [WidgetsBindingObserver]:
///
/// ```dart
/// class _MyGameState extends State<MyGame>
///     with WidgetsBindingObserver, BoardScreenGuard<MyGame> { ... }
/// ```
mixin BoardScreenGuard<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  /// Small delay so the window is fully in front before the flag is dropped.
  static const Duration secureReleaseDelay = Duration(milliseconds: 350);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Entered straight from a trigger: the screen may already be in front.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      releaseSecureSoon();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back to the front (unlock, home-button return) clears the secure
    // window shortly after, so the board view is normal again.
    if (state == AppLifecycleState.resumed) {
      releaseSecureSoon();
    }
  }

  /// Drops the native secure flag once the screen is really visible again.
  void releaseSecureSoon() {
    Future<void>.delayed(secureReleaseDelay, () {
      if (mounted) SystemGuard.disableSecure();
    });
  }

  /// Back handler shared by the app-bar button and the system back gesture.
  ///
  /// After a quick-switch launch the stack holds only this screen, so there is
  /// nothing to pop; in that case we swap this route for the home screen
  /// instead of leaving a blank/black window behind.
  void handleBoardBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      );
    }
  }

  /// Wraps a board [child] so back presses route through [handleBoardBack].
  Widget guardBoard(Widget child) {
    return PopScope(
      canPop: Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) handleBoardBack();
      },
      child: child,
    );
  }
}
