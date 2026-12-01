import 'package:shared_preferences/shared_preferences.dart';

/// Persistent settings for the web portal screen.
///
/// Every value carries a safe default and is clamped on load, so a corrupted
/// or hand-edited store can never push the triggers into an unusable range.
class PortalPrefs {
  PortalPrefs({
    this.autoLockSeconds = defaultAutoLockSeconds,
    this.shakeThreshold = defaultShakeThreshold,
    this.dotOpacity = defaultDotOpacity,
    this.dotTopOffset = defaultDotTopOffset,
    this.flipLockEnabled = true,
    this.volumeDoubleEnabled = true,
    this.twoFingerEnabled = true,
    this.threeFingerEnabled = true,
    this.focusLossEnabled = true,
    this.backButtonLockEnabled = false,
    this.clearCacheOnSwitch = false,
    this.quickSwitchGame = gameClassic,
  });

  static const String _kAutoLock = 'autoLockSeconds';
  static const String _kShake = 'shakeThreshold';
  static const String _kDotOpacity = 'dotOpacity';
  static const String _kDotTop = 'dotTopOffset';
  static const String _kFlip = 'flipLockEnabled';
  static const String _kVolume = 'volumeDoubleEnabled';
  static const String _kTwoFinger = 'twoFingerEnabled';
  static const String _kThreeFinger = 'threeFingerEnabled';
  static const String _kFocusLoss = 'focusLossEnabled';
  static const String _kBackLock = 'backButtonLockEnabled';
  static const String _kClearCache = 'clearCacheOnSwitch';
  static const String _kQuickSwitchGame = 'quickSwitchGame';

  /// Allowed values for [quickSwitchGame].
  static const String gameClassic = '2048';
  static const String gameBlockBlast = 'block_blast';
  static const String gameWaterSort = 'water_sort';
  static const String gameMinesweeper = 'minesweeper';
  static const String gameRandom = 'random';
  static const List<String> quickSwitchGameOptions = <String>[
    gameClassic,
    gameBlockBlast,
    gameWaterSort,
    gameMinesweeper,
    gameRandom,
  ];

  static const int defaultAutoLockSeconds = 60;
  static const double defaultShakeThreshold = 6.0;
  static const double defaultDotOpacity = 0.7;
  static const double defaultDotTopOffset = 64.0;

  static const int minAutoLockSeconds = 15;
  static const int maxAutoLockSeconds = 600;
  static const double minShakeThreshold = 2.5;
  static const double maxShakeThreshold = 20.0;
  static const double minDotOpacity = 0.2;
  static const double maxDotOpacity = 1.0;
  static const double minDotTopOffset = 0.0;
  static const double maxDotTopOffset = 160.0;

  int autoLockSeconds;
  double shakeThreshold;
  double dotOpacity;
  double dotTopOffset;
  bool flipLockEnabled;
  bool volumeDoubleEnabled;
  bool twoFingerEnabled;
  bool threeFingerEnabled;
  bool focusLossEnabled;
  bool backButtonLockEnabled;
  bool clearCacheOnSwitch;

  /// Which game opens on the instant quick-switch exit. One of
  /// [quickSwitchGameOptions]; falls back to [gameClassic].
  String quickSwitchGame;

  static String clampQuickSwitchGame(String? value) =>
      quickSwitchGameOptions.contains(value) ? value! : gameClassic;

  static int clampAutoLock(int value) =>
      value.clamp(minAutoLockSeconds, maxAutoLockSeconds);

  static double clampShake(double value) =>
      value.clamp(minShakeThreshold, maxShakeThreshold).toDouble();

  static double clampOpacity(double value) =>
      value.clamp(minDotOpacity, maxDotOpacity).toDouble();

  static double clampDotTop(double value) =>
      value.clamp(minDotTopOffset, maxDotTopOffset).toDouble();

  /// Reads the store, filling in defaults for anything missing.
  static Future<PortalPrefs> load() async {
    final store = await SharedPreferences.getInstance();
    return PortalPrefs(
      autoLockSeconds:
          clampAutoLock(store.getInt(_kAutoLock) ?? defaultAutoLockSeconds),
      shakeThreshold:
          clampShake(store.getDouble(_kShake) ?? defaultShakeThreshold),
      dotOpacity:
          clampOpacity(store.getDouble(_kDotOpacity) ?? defaultDotOpacity),
      dotTopOffset:
          clampDotTop(store.getDouble(_kDotTop) ?? defaultDotTopOffset),
      flipLockEnabled: store.getBool(_kFlip) ?? true,
      volumeDoubleEnabled: store.getBool(_kVolume) ?? true,
      twoFingerEnabled: store.getBool(_kTwoFinger) ?? true,
      threeFingerEnabled: store.getBool(_kThreeFinger) ?? true,
      focusLossEnabled: store.getBool(_kFocusLoss) ?? true,
      backButtonLockEnabled: store.getBool(_kBackLock) ?? false,
      clearCacheOnSwitch: store.getBool(_kClearCache) ?? false,
      quickSwitchGame:
          clampQuickSwitchGame(store.getString(_kQuickSwitchGame)),
    );
  }

  /// Writes every field back, clamped to its valid range.
  Future<void> save() async {
    final store = await SharedPreferences.getInstance();
    await store.setInt(_kAutoLock, clampAutoLock(autoLockSeconds));
    await store.setDouble(_kShake, clampShake(shakeThreshold));
    await store.setDouble(_kDotOpacity, clampOpacity(dotOpacity));
    await store.setDouble(_kDotTop, clampDotTop(dotTopOffset));
    await store.setBool(_kFlip, flipLockEnabled);
    await store.setBool(_kVolume, volumeDoubleEnabled);
    await store.setBool(_kTwoFinger, twoFingerEnabled);
    await store.setBool(_kThreeFinger, threeFingerEnabled);
    await store.setBool(_kFocusLoss, focusLossEnabled);
    await store.setBool(_kBackLock, backButtonLockEnabled);
    await store.setBool(_kClearCache, clearCacheOnSwitch);
    await store.setString(
      _kQuickSwitchGame,
      clampQuickSwitchGame(quickSwitchGame),
    );
  }
}
