import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'games/quick_switch_launcher.dart';
import 'quick_switch_settings.dart';
import 'storage/portal_prefs.dart';
import 'system_guard.dart';

/// The web portal screen.
///
/// Opened from the home search field the moment the access pin is typed. It
/// hosts a single web app and turns any of the ten quick-switch triggers into
/// an instant jump to the mid-game 2048 board.
class PortalView extends StatefulWidget {
  const PortalView({super.key});

  @override
  State<PortalView> createState() => _PortalViewState();
}

class _PortalViewState extends State<PortalView> with WidgetsBindingObserver {
  // The only place a web address is spelled out. Nothing else in the code
  // refers to the site by name.
  static const String _portalUrl = 'https://web.telegram.org/k/';

  static const String _userAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static const Duration _graceWindow = Duration(milliseconds: 800);
  static const Duration _flipMemory = Duration(milliseconds: 1500);

  Key _webViewKey = UniqueKey();
  InAppWebViewController? _webController;

  PortalPrefs _prefs = PortalPrefs();
  DateTime _startedAt = DateTime.now();

  double _progress = 0;
  bool _loading = true;
  bool _hasError = false;

  bool _isSwitching = false;
  bool _isSettingsOpen = false;
  bool _isSystemDialogOpen = false;

  Timer? _inactivityTimer;

  StreamSubscription<dynamic>? _shakeSub;
  StreamSubscription<AccelerometerEvent>? _flipSub;
  StreamSubscription<void>? _focusSub;
  StreamSubscription<bool>? _dialogSub;
  StreamSubscription<void>? _volumeSub;
  StreamSubscription<void>? _twoFingerSub;
  StreamSubscription<void>? _threeFingerSub;
  StreamSubscription<void>? _touchSub;

  DateTime? _shakeSpikeAt;
  DateTime? _lastUprightAt;

  // --------------------------------------------------------------- lifecycle

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startedAt = DateTime.now();
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelTriggers();
    unawaited(SystemGuard.setPortalActive(false));
    unawaited(SystemGuard.setKeepScreenOn(false));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // The lifecycle lock stays armed even while settings are open, so the
      // portal is never left exposed on the lockscreen or in recents.
      if (_isSystemDialogOpen) return;
      unawaited(_triggerQuickSwitch());
    }
  }

  Future<void> _bootstrap() async {
    _prefs = await PortalPrefs.load();
    if (!mounted) return;
    await _syncNative();
    _bindNativeEvents();
    _startSensors();
    _resetInactivityTimer();
    if (mounted) setState(() {});
  }

  Future<void> _syncNative() async {
    await SystemGuard.syncTriggerFlags(
      twoFinger: _prefs.twoFingerEnabled,
      threeFinger: _prefs.threeFingerEnabled,
      volumeDouble: _prefs.volumeDoubleEnabled,
    );
    await SystemGuard.setPortalActive(true);
    await SystemGuard.enableSecure();
    await SystemGuard.setKeepScreenOn(true);
  }

  // ------------------------------------------------------------ native wiring

  void _bindNativeEvents() {
    _focusSub = SystemGuard.focusLostEvents.listen((_) {
      if (!_prefs.focusLossEnabled || _isSystemDialogOpen || _isSettingsOpen) {
        return;
      }
      unawaited(_triggerQuickSwitch());
    });

    _dialogSub = SystemGuard.systemDialogEvents.listen((open) {
      _isSystemDialogOpen = open;
      if (!open) _resetInactivityTimer();
    });

    _volumeSub = SystemGuard.volumeDoublePressEvents.listen((_) {
      if (!_prefs.volumeDoubleEnabled || _isSettingsOpen) return;
      unawaited(_triggerQuickSwitch());
    });

    _twoFingerSub = SystemGuard.twoFingerSwipeEvents.listen((_) {
      if (!_prefs.twoFingerEnabled || _isSettingsOpen) return;
      unawaited(_triggerQuickSwitch());
    });

    _threeFingerSub = SystemGuard.threeFingerTapEvents.listen((_) {
      if (!_prefs.threeFingerEnabled || _isSettingsOpen) return;
      unawaited(_triggerQuickSwitch());
    });

    _touchSub = SystemGuard.nativeTouchEvents.listen((_) {
      _resetInactivityTimer();
    });
  }

  // ----------------------------------------------------------------- sensors

  void _startSensors() {
    _shakeSub = userAccelerometerEventStream().listen(
      (event) {
        _handleShakeSample(
          math.sqrt(event.x * event.x + event.y * event.y + event.z * event.z),
        );
      },
      onError: (_) {
        // Fall back to the plain accelerometer when the linear sensor is not
        // available on this device.
        _shakeSub?.cancel();
        _shakeSub = accelerometerEventStream().listen(
          (event) {
            final magnitude = math.sqrt(
              event.x * event.x + event.y * event.y + event.z * event.z,
            );
            _handleShakeSample((magnitude - 9.81).abs());
          },
          onError: (_) {},
        );
      },
    );

    _flipSub = accelerometerEventStream().listen(
      _handleFlipSample,
      onError: (_) {},
    );
  }

  void _handleShakeSample(double magnitude) {
    if (_isSwitching || _isSettingsOpen) return;
    if (DateTime.now().difference(_startedAt) < _graceWindow) return;
    if (magnitude < _prefs.shakeThreshold) return;

    final now = DateTime.now();
    final previous = _shakeSpikeAt;
    if (previous == null) {
      _shakeSpikeAt = now;
      return;
    }

    final gap = now.difference(previous).inMilliseconds;
    if (gap >= 80 && gap <= 450) {
      _shakeSpikeAt = null;
      unawaited(_triggerQuickSwitch());
    } else {
      _shakeSpikeAt = now;
    }
  }

  void _handleFlipSample(AccelerometerEvent event) {
    if (_isSwitching || _isSettingsOpen || !_prefs.flipLockEnabled) return;

    final now = DateTime.now();
    if (now.difference(_startedAt) < _graceWindow) return;

    // Remember that the phone was held upright or tilted.
    if (event.z > -1.0) {
      _lastUprightAt = now;
      return;
    }

    final flat = event.z < -8.5 &&
        event.x.abs() < 4.5 &&
        event.y.abs() < 4.5;
    if (!flat) return;

    final upright = _lastUprightAt;
    if (upright != null && now.difference(upright) <= _flipMemory) {
      _lastUprightAt = null;
      unawaited(_triggerQuickSwitch());
    }
  }

  // -------------------------------------------------------- inactivity timer

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    if (_isSwitching || _isSettingsOpen || _isSystemDialogOpen) return;
    _inactivityTimer = Timer(
      Duration(seconds: _prefs.autoLockSeconds),
      () => unawaited(_triggerQuickSwitch()),
    );
  }

  // ------------------------------------------------------------ instant exit

  /// The single quick-switch path. Every trigger funnels through here, and the
  /// `_isSwitching` lock makes sure it can only ever run once.
  Future<void> _triggerQuickSwitch() async {
    if (_isSwitching) return;
    _isSwitching = true;

    FocusManager.instance.primaryFocus?.unfocus();
    _cancelTriggers();

    // Kill live media in the page before the WebView goes away.
    final controller = _webController;
    if (controller != null) {
      unawaited(controller.evaluateJavascript(
        source: 'window.__killStreams && window.__killStreams();',
      ));
      unawaited(controller.loadUrl(
        urlRequest: URLRequest(url: WebUri('about:blank')),
      ));
    }

    unawaited(SystemGuard.setPortalActive(false));
    unawaited(SystemGuard.instantCleanup());
    unawaited(SystemGuard.setKeepScreenOn(false));

    if (_prefs.clearCacheOnSwitch) {
      // Cache only. Cookies, local storage and databases stay untouched.
      unawaited(InAppWebViewController.clearAllCache());
    }

    if (!mounted) return;
    await Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => buildQuickSwitchScreen(_prefs.quickSwitchGame),
      ),
      (route) => false,
    );
  }

  void _cancelTriggers() {
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
    unawaited(_shakeSub?.cancel());
    unawaited(_flipSub?.cancel());
    unawaited(_focusSub?.cancel());
    unawaited(_dialogSub?.cancel());
    unawaited(_volumeSub?.cancel());
    unawaited(_twoFingerSub?.cancel());
    unawaited(_threeFingerSub?.cancel());
    unawaited(_touchSub?.cancel());
  }

  // --------------------------------------------------------------- triggers

  Future<void> _handleBack() async {
    if (_isSwitching) return;

    if (_prefs.backButtonLockEnabled) {
      await _triggerQuickSwitch();
      return;
    }

    final controller = _webController;
    if (controller != null && await controller.canGoBack()) {
      await controller.goBack();
    }
    // Otherwise the back press is simply ignored.
  }

  /// Opens the quick-switch settings screen.
  ///
  /// The screen talks back through its popped value: `'reload'` refreshes the
  /// page, `'reset'` wipes every trace and jumps to the board, anything else
  /// just applies the freshly saved preferences.
  Future<void> _openSettings() async {
    if (_isSwitching) return;
    _isSettingsOpen = true;
    await SystemGuard.setPortalActive(false);
    if (!mounted) return;

    String? result;
    try {
      result = await Navigator.of(context, rootNavigator: true).push<String>(
        MaterialPageRoute<String>(
          builder: (_) =>
              QuickSwitchSettingsScreen(webController: _webController),
        ),
      );
    } finally {
      if (result == 'reset') {
        // Everything was wiped, so the portal never comes back to the front.
        _isSettingsOpen = false;
        await _triggerQuickSwitch();
      } else if (!_isSwitching && mounted) {
        _isSettingsOpen = false;
        final prefs = await PortalPrefs.load();
        if (mounted) {
          _prefs = prefs;
          setState(() {});

          await SystemGuard.syncTriggerFlags(
            twoFinger: _prefs.twoFingerEnabled,
            threeFinger: _prefs.threeFingerEnabled,
            volumeDouble: _prefs.volumeDoubleEnabled,
          );
          await SystemGuard.setPortalActive(true);
          _resetInactivityTimer();

          if (result == 'reload') {
            setState(() {
              _hasError = false;
              _loading = true;
              _progress = 0;
            });
            await _webController?.loadUrl(
              urlRequest: URLRequest(url: WebUri(_portalUrl)),
            );
          }
        }
      }
    }
  }

  // -------------------------------------------------------------------- web

  InAppWebViewSettings get _settings => InAppWebViewSettings(
        javaScriptEnabled: true,
        isInspectable: false,
        domStorageEnabled: true,
        databaseEnabled: true,
        cacheEnabled: true,
        thirdPartyCookiesEnabled: true,
        allowsInlineMediaPlayback: true,
        mediaPlaybackRequiresUserGesture: false,
        javaScriptCanOpenWindowsAutomatically: true,
        supportMultipleWindows: true,
        useHybridComposition: true,
        supportZoom: false,
        builtInZoomControls: false,
        allowFileAccess: false,
        allowContentAccess: true,
        mixedContentMode: MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
        userAgent: _userAgent,
      );

  void _onWebViewCreated(InAppWebViewController controller) {
    _webController = controller;
    controller.addJavaScriptHandler(
      handlerName: 'portalActivity',
      callback: (args) {
        _resetInactivityTimer();
        return null;
      },
    );
  }

  void _onProgress(int progress) {
    if (!mounted) return;
    setState(() {
      _progress = progress / 100;
      _loading = progress < 100;
    });
  }

  void _recreateWebView() {
    if (!mounted) return;
    setState(() {
      _webViewKey = UniqueKey();
      _hasError = false;
      _loading = true;
      _progress = 0;
    });
  }

  void _retry() {
    setState(() {
      _hasError = false;
      _loading = true;
      _progress = 0;
    });
    unawaited(_webController?.loadUrl(
      urlRequest: URLRequest(url: WebUri(_portalUrl)),
    ));
  }

  // ------------------------------------------------------------------- ui

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_handleBack());
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: _buildWebView()),
              if (_hasError) Positioned.fill(child: _buildErrorOverlay()),
              if (_loading && !_hasError)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: _progress > 0 && _progress < 1 ? _progress : null,
                  ),
                ),
              // Kept as the very last child so it stays tappable above every
              // overlay, including the offline screen.
              _buildDotButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWebView() {
    return InAppWebView(
      key: _webViewKey,
      initialUrlRequest: URLRequest(url: WebUri(_portalUrl)),
      initialSettings: _settings,
      initialUserScripts: UnmodifiableListView<UserScript>(<UserScript>[
        UserScript(
          source: _pageScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
      ]),
      onWebViewCreated: _onWebViewCreated,
      onLoadStop: (controller, url) {
        unawaited(SystemGuard.flushCookies());
      },
      onProgressChanged: (controller, progress) => _onProgress(progress),
      onRenderProcessGone: (controller, detail) {
        _recreateWebView();
      },
      onDownloadStartRequest: (controller, request) {
        // Zero-download policy: the request is simply ignored.
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame ?? false) {
          if (mounted) setState(() => _hasError = true);
        }
      },
      shouldOverrideUrlLoading: (controller, action) async {
        final uri = action.request.url;
        if (uri == null) return NavigationActionPolicy.ALLOW;
        final raw = uri.toString().toLowerCase();
        final scheme = uri.scheme.toLowerCase();
        if (scheme == 'http' || scheme == 'https' || raw.startsWith('about')) {
          return NavigationActionPolicy.ALLOW;
        }
        // intent:, tg:, tel:, mailto:, market: and friends never leave the app.
        return NavigationActionPolicy.CANCEL;
      },
      onCreateWindow: (controller, action) async {
        final url = action.request.url?.toString() ?? '';
        if (url.startsWith('http://') || url.startsWith('https://')) {
          unawaited(controller.loadUrl(urlRequest: action.request));
        }
        // Never hand a blank popup to the main session.
        return false;
      },
      onPermissionRequest: (controller, request) async {
        var needsCamera = false;
        var needsMic = false;
        for (final resource in request.resources) {
          final name = resource.toString().toUpperCase();
          if (name.contains('CAMERA') || name.contains('VIDEO')) {
            needsCamera = true;
          }
          if (name.contains('MICROPHONE') || name.contains('AUDIO')) {
            needsMic = true;
          }
        }

        if (needsCamera && !await Permission.camera.isGranted) {
          await SystemGuard.setDialogActive(true);
          await Permission.camera.request();
          await SystemGuard.setDialogActive(false);
        }
        if (needsMic && !await Permission.microphone.isGranted) {
          await SystemGuard.setDialogActive(true);
          await Permission.microphone.request();
          await SystemGuard.setDialogActive(false);
        }

        final cameraOk = !needsCamera || await Permission.camera.isGranted;
        final micOk = !needsMic || await Permission.microphone.isGranted;
        return PermissionResponse(
          resources: request.resources,
          action: (cameraOk && micOk)
              ? PermissionResponseAction.GRANT
              : PermissionResponseAction.DENY,
        );
      },
    );
  }

  Widget _buildErrorOverlay() {
    return ColoredBox(
      color: const Color(0xFFFAF8EF),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.wifi_off_rounded, size: 56, color: Color(0xFF8F7A66)),
            const SizedBox(height: 14),
            const Text(
              'No internet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'Check your connection and try again.',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDotButton() {
    final opacity = _prefs.dotOpacity;
    return Positioned(
      top: _prefs.dotTopOffset,
      right: 0,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(_triggerQuickSwitch()),
        onLongPress: () => unawaited(_openSettings()),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: opacity),
                border: Border.all(
                  color: Colors.black.withValues(alpha: 0.35 * opacity),
                  width: 1.5,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 3,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Injected into every frame (including embedded frames) at document start.
  ///
  /// It blocks notifications and downloads, tracks live media so it can be
  /// killed instantly, and keeps the inactivity timer alive while the user is
  /// typing or on a call.
  static const String _pageScript = '''
(function () {
  try {
    try {
      window.Notification = function () {};
      window.Notification.permission = 'denied';
      window.Notification.requestPermission = function () {
        return Promise.resolve('denied');
      };
    } catch (e) {}

    try {
      if (window.ServiceWorkerRegistration && window.ServiceWorkerRegistration.prototype) {
        window.ServiceWorkerRegistration.prototype.showNotification = function () {
          return Promise.resolve();
        };
      }
    } catch (e) {}

    try {
      document.addEventListener('click', function (ev) {
        var node = ev.target;
        while (node && node.tagName !== 'A') { node = node.parentElement; }
        if (node && node.hasAttribute && node.hasAttribute('download')) {
          ev.preventDefault();
          ev.stopPropagation();
        }
      }, true);
    } catch (e) {}

    try {
      var nativeClick = HTMLAnchorElement.prototype.click;
      HTMLAnchorElement.prototype.click = function () {
        if (this.hasAttribute && this.hasAttribute('download')) { return; }
        return nativeClick.apply(this, arguments);
      };
    } catch (e) {}

    try {
      window.__activeStreams = window.__activeStreams || [];
      if (navigator.mediaDevices && navigator.mediaDevices.getUserMedia) {
        var nativeGum = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
        navigator.mediaDevices.getUserMedia = function (constraints) {
          return nativeGum(constraints).then(function (stream) {
            try { window.__activeStreams.push(stream); } catch (e) {}
            return stream;
          });
        };
      }
      window.__killStreams = function () {
        try {
          for (var i = 0; i < window.__activeStreams.length; i++) {
            try {
              var tracks = window.__activeStreams[i].getTracks();
              for (var j = 0; j < tracks.length; j++) { tracks[j].stop(); }
            } catch (e) {}
          }
          window.__activeStreams = [];
        } catch (e) {}
        try {
          var media = document.querySelectorAll('audio, video');
          for (var k = 0; k < media.length; k++) {
            try { media[k].pause(); } catch (e) {}
            try { media[k].muted = true; } catch (e) {}
            try { media[k].srcObject = null; } catch (e) {}
          }
        } catch (e) {}
      };
    } catch (e) {}

    try {
      if (window === window.top) {
        var lastPing = 0;
        var ping = function () {
          var now = Date.now();
          if (now - lastPing > 3000) {
            lastPing = now;
            try { window.flutter_inappwebview.callHandler('portalActivity'); } catch (e) {}
          }
        };
        window.addEventListener('keydown', ping, true);
        window.addEventListener('input', ping, true);
      }
    } catch (e) {}

    try {
      setInterval(function () {
        var active = false;
        try {
          for (var i = 0; i < window.__activeStreams.length; i++) {
            var tracks = window.__activeStreams[i].getTracks();
            for (var j = 0; j < tracks.length; j++) {
              if (tracks[j].readyState === 'live') { active = true; }
            }
          }
        } catch (e) {}
        try {
          var media = document.querySelectorAll('audio, video');
          for (var k = 0; k < media.length; k++) {
            if (media[k].srcObject) { active = true; }
          }
        } catch (e) {}
        if (active) {
          try { window.flutter_inappwebview.callHandler('portalActivity'); } catch (e) {}
        }
      }, 5000);
    } catch (e) {}
  } catch (e) {}
})();
''';
}
