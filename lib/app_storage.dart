import 'package:shared_preferences/shared_preferences.dart';

/// A persisted 2048 board snapshot.
class SavedGame {
  const SavedGame({
    required this.board,
    required this.score,
    required this.reachedWin,
    required this.keepPlaying,
  });

  final List<List<int>> board;
  final int score;
  final bool reachedWin;
  final bool keepPlaying;
}

/// Thin wrapper around [SharedPreferences] that owns every storage key used by
/// the game. Keeping the keys in one place avoids typos and keeps the stored
/// data easy to reason about.
class AppStorage {
  AppStorage._();

  /// Factory pin used for the very first launch.
  static const String defaultAccessPin = '71117';

  static const String _kAccessPin = 'accessPin';
  static const String _kBestScore = 'bestScore';
  static const String _kGamesPlayed = 'gamesPlayed';
  static const String _kThemeName = 'boardThemeName';
  static const String _kBlockBlastBest = 'blockBlastBestScore';
  static const String _kBlockBlastGames = 'blockBlastGamesPlayed';
  static const String _kWaterSortLevel = 'waterSortLevel';
  static const String _kMinesweeperBest = 'minesweeperBestTime';
  static const String _kBoard = 'savedBoardCsv';
  static const String _kGameScore = 'savedScore';
  static const String _kGameWon = 'savedReachedWin';
  static const String _kKeepPlaying = 'savedKeepPlaying';

  static Future<SharedPreferences> get _prefs =>
      SharedPreferences.getInstance();

  static Future<String> readAccessPin() async =>
      (await _prefs).getString(_kAccessPin) ?? defaultAccessPin;

  static Future<void> writeAccessPin(String pin) async =>
      (await _prefs).setString(_kAccessPin, pin);

  static Future<int> readBestScore() async =>
      (await _prefs).getInt(_kBestScore) ?? 0;

  static Future<int> readGamesPlayed() async =>
      (await _prefs).getInt(_kGamesPlayed) ?? 0;

  /// Counts one more started game, keeping the home screen stats in sync.
  static Future<void> bumpGamesPlayed() async {
    final prefs = await _prefs;
    await prefs.setInt(_kGamesPlayed, (prefs.getInt(_kGamesPlayed) ?? 0) + 1);
  }

  // ------------------------------------------------------- Block Blast stats

  static Future<int> readBlockBlastBest() async =>
      (await _prefs).getInt(_kBlockBlastBest) ?? 0;

  static Future<void> saveBlockBlastBest(int best) async =>
      (await _prefs).setInt(_kBlockBlastBest, best);

  static Future<int> readBlockBlastGames() async =>
      (await _prefs).getInt(_kBlockBlastGames) ?? 0;

  /// Counts one more started Block Blast game.
  static Future<void> bumpBlockBlastGames() async {
    final prefs = await _prefs;
    await prefs.setInt(
      _kBlockBlastGames,
      (prefs.getInt(_kBlockBlastGames) ?? 0) + 1,
    );
  }

  // ------------------------------------------------------ Water Sort progress

  static Future<int> readWaterSortLevel() async =>
      (await _prefs).getInt(_kWaterSortLevel) ?? 1;

  static Future<void> saveWaterSortLevel(int level) async =>
      (await _prefs).setInt(_kWaterSortLevel, level);

  // --------------------------------------------------- Minesweeper best time

  /// Best (lowest) winning time in seconds, or `0` when no game was cleared.
  static Future<int> readMinesweeperBest() async =>
      (await _prefs).getInt(_kMinesweeperBest) ?? 0;

  static Future<void> saveMinesweeperBest(int seconds) async =>
      (await _prefs).setInt(_kMinesweeperBest, seconds);

  static Future<String?> readThemeName() async =>
      (await _prefs).getString(_kThemeName);

  static Future<void> writeThemeName(String name) async =>
      (await _prefs).setString(_kThemeName, name);

  /// Persists the running game plus the best score in a single write.
  static Future<void> saveGame({
    required List<List<int>> board,
    required int score,
    required int best,
    required bool reachedWin,
    required bool keepPlaying,
  }) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kBoard,
      board.map((row) => row.join(',')).join(';'),
    );
    await prefs.setInt(_kGameScore, score);
    await prefs.setInt(_kBestScore, best);
    await prefs.setBool(_kGameWon, reachedWin);
    await prefs.setBool(_kKeepPlaying, keepPlaying);
  }

  static Future<void> saveBestScore(int best) async =>
      (await _prefs).setInt(_kBestScore, best);

  /// Returns the previously saved game, or `null` when there is nothing to
  /// resume.
  static Future<SavedGame?> readGame() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kBoard);
    if (raw == null || raw.isEmpty) return null;

    final rows = raw.split(';');
    if (rows.length != 4) return null;

    final board = <List<int>>[];
    for (final row in rows) {
      final parts = row.split(',');
      if (parts.length != 4) return null;
      board.add(parts.map(int.parse).toList());
    }

    return SavedGame(
      board: board,
      score: prefs.getInt(_kGameScore) ?? 0,
      reachedWin: prefs.getBool(_kGameWon) ?? false,
      keepPlaying: prefs.getBool(_kKeepPlaying) ?? false,
    );
  }

  static Future<bool> hasSavedGame() async =>
      (await _prefs).containsKey(_kBoard);

  static Future<void> clearSavedGame() async {
    final prefs = await _prefs;
    await prefs.remove(_kBoard);
    await prefs.remove(_kGameScore);
    await prefs.remove(_kGameWon);
    await prefs.remove(_kKeepPlaying);
  }
}
