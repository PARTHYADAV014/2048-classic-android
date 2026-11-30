import 'dart:async';

import 'package:flutter/services.dart';

/// Dart side of the native `system_guard` bridge.
///
/// The bridge carries two kinds of traffic:
///  * outbound commands that toggle native behaviour (secure window, guard
///    flags, keep-screen-on, instant cleanup);
///  * inbound events coming from the host activity (focus loss, dialog
///    guards, gesture triggers, touch activity).
class SystemGuard {
  SystemGuard._();

  static const MethodChannel _channel =
      MethodChannel('com.desi.arcademinigames/system_guard');

  static final StreamController<void> _focusLost =
      StreamController<void>.broadcast();
  static final StreamController<bool> _systemDialogChanged =
      StreamController<bool>.broadcast();
  static final StreamController<void> _volumeDoublePress =
      StreamController<void>.broadcast();
  static final StreamController<void> _twoFingerSwipe =
      StreamController<void>.broadcast();
  static final StreamController<void> _threeFingerTap =
      StreamController<void>.broadcast();
  static final StreamController<void> _nativeTouch =
      StreamController<void>.broadcast();

  /// Emits whenever the native window genuinely loses focus.
  static Stream<void> get focusLostEvents => _focusLost.stream;

  /// Emits `true` while a system picker/permission dialog is in front.
  static Stream<bool> get systemDialogEvents => _systemDialogChanged.stream;

  static Stream<void> get volumeDoublePressEvents => _volumeDoublePress.stream;

  static Stream<void> get twoFingerSwipeEvents => _twoFingerSwipe.stream;

  static Stream<void> get threeFingerTapEvents => _threeFingerTap.stream;

  static Stream<void> get nativeTouchEvents => _nativeTouch.stream;

  /// Registers the inbound method handler. Safe to call once at start-up.
  static Future<void> attach() async {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'focusLost':
          _emitVoid(_focusLost);
        case 'onSystemDialogChanged':
          final active = call.arguments as bool? ?? false;
          if (!_systemDialogChanged.isClosed) _systemDialogChanged.add(active);
        case 'volumeDoublePress':
          _emitVoid(_volumeDoublePress);
        case 'twoFingerSwipe':
          _emitVoid(_twoFingerSwipe);
        case 'threeFingerTap':
          _emitVoid(_threeFingerTap);
        case 'nativeTouchActivity':
          _emitVoid(_nativeTouch);
      }
      return null;
    });
  }

  static void _emitVoid(StreamController<void> controller) {
    if (!controller.isClosed) controller.add(null);
  }

  static Future<void> enableSecure() => _invoke('enableSecure');

  static Future<void> disableSecure() => _invoke('disableSecure');

  /// Turns the native gesture triggers on or off for the portal screen.
  static Future<void> setPortalActive(bool active) =>
      _invoke('setPortalActive', active);

  /// Pushes the current trigger toggles to the native side.
  static Future<void> syncTriggerFlags({
    required bool twoFinger,
    required bool threeFinger,
    required bool volumeDouble,
  }) =>
      _invoke('syncTriggerFlags', <String, bool>{
        'twoFingerEnabled': twoFinger,
        'threeFingerEnabled': threeFinger,
        'volumeDoubleEnabled': volumeDouble,
      });

  /// Raises or lowers the native system-dialog guard.
  static Future<void> setDialogActive(bool active) =>
      _invoke('markSystemDialogActive', active);

  /// Convenience used right before a permission prompt is shown.
  static Future<void> notifyDialogOpening() => setDialogActive(true);

  static Future<void> flushCookies() => _invoke('flushCookies');

  static Future<void> setKeepScreenOn(bool on) => _invoke('setKeepScreenOn', on);

  static Future<void> instantCleanup() => _invoke('instantCleanup');

  static Future<void> _invoke(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<Object?>(method, arguments);
    } on MissingPluginException {
      // No native bridge (desktop/web preview); the game still works.
    } on PlatformException {
      // Ignore platform-side failures, the game must never crash for this.
    }
  }
}
