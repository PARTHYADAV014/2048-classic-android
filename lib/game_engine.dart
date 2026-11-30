import 'dart:math';

/// Swipe direction for a board move.
enum MoveDirection { up, down, left, right }

/// A single numbered tile on the board.
class GameTile {
  GameTile({
    required this.id,
    required this.value,
    required this.row,
    required this.col,
  });

  /// Stable identity used by the UI to animate a tile between cells.
  final int id;
  int value;
  int row;
  int col;
}

/// Requested position of a tile during the slide phase of a move.
class TileStep {
  const TileStep(this.tileId, this.row, this.col);
  final int tileId;
  final int row;
  final int col;
}

/// A merge that must be applied after the slide phase has finished.
class MergeRecord {
  const MergeRecord({
    required this.survivorId,
    required this.newValue,
    required this.absorbedIds,
  });

  final int survivorId;
  final int newValue;
  final List<int> absorbedIds;
}

/// Result of [GameEngine.computeMove]: a pure description of what a move does,
/// split into a slide phase and a merge phase so the UI can animate both.
class MoveOutcome {
  const MoveOutcome({
    required this.moved,
    required this.steps,
    required this.merges,
    required this.absorbedIds,
    required this.gainedScore,
  });

  final bool moved;
  final List<TileStep> steps;
  final List<MergeRecord> merges;
  final List<int> absorbedIds;
  final int gainedScore;
}

/// Immutable snapshot used by the single-step undo.
class GameSnapshot {
  const GameSnapshot({
    required this.values,
    required this.score,
    required this.reachedWin,
    required this.keepPlaying,
  });

  final List<List<int>> values;
  final int score;
  final bool reachedWin;
  final bool keepPlaying;
}

class _Group {
  _Group({required this.value, required this.merged, required this.members});

  int value;
  bool merged;
  final List<GameTile> members;
}

/// Classic 4x4 / 2048 rules, completely independent from the UI.
class GameEngine {
  GameEngine({int? seed}) : _rng = Random(seed);

  static const int size = 4;

  /// Board used by the quick-switch launch. It mimics a real mid-game position:
  /// values descend across rows and the bottom-right area still has free cells.
  static const List<List<int>> alibiTemplate = <List<int>>[
    <int>[512, 256, 128, 64],
    <int>[256, 128, 64, 32],
    <int>[32, 16, 8, 0],
    <int>[4, 2, 0, 0],
  ];

  final Random _rng;
  final List<GameTile> tiles = <GameTile>[];

  int score = 0;
  bool reachedWin = false;
  bool keepPlaying = false;

  int _nextId = 1;
  int _newId() => _nextId++;

  /// Starts a brand new game with the usual two starting tiles.
  void startNew() {
    tiles.clear();
    score = 0;
    reachedWin = false;
    keepPlaying = false;
    _nextId = 1;
    spawnTile();
    spawnTile();
  }

  /// Builds the pre-filled mid-game board used by the quick-switch launch.
  void startAlibiBoard() {
    tiles.clear();
    _nextId = 1;
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        final value = alibiTemplate[r][c];
        if (value != 0) {
          tiles.add(GameTile(id: _newId(), value: value, row: r, col: c));
        }
      }
    }
    score = 3450 + _rng.nextInt(6890 - 3450 + 1);
    reachedWin = true;
    keepPlaying = true;
  }

  /// Rebuilds the board from a persisted snapshot.
  void loadValues(
    List<List<int>> values,
    int savedScore,
    bool savedReachedWin,
    bool savedKeepPlaying,
  ) {
    tiles.clear();
    _nextId = 1;
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        final value = values[r][c];
        if (value != 0) {
          tiles.add(GameTile(id: _newId(), value: value, row: r, col: c));
        }
      }
    }
    score = savedScore;
    reachedWin = savedReachedWin;
    keepPlaying = savedKeepPlaying;
  }

  /// Plain value grid, handy for persistence and collision checks.
  List<List<int>> get valueGrid {
    final grid = List<List<int>>.generate(size, (_) => List<int>.filled(size, 0));
    for (final tile in tiles) {
      grid[tile.row][tile.col] = tile.value;
    }
    return grid;
  }

  /// Adds one random tile (90% chance of a 2, 10% of a 4) to a free cell.
  GameTile? spawnTile() {
    final occupied = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );
    for (final tile in tiles) {
      occupied[tile.row][tile.col] = true;
    }

    final free = <List<int>>[];
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        if (!occupied[r][c]) free.add(<int>[r, c]);
      }
    }
    if (free.isEmpty) return null;

    final cell = free[_rng.nextInt(free.length)];
    final value = _rng.nextDouble() < 0.9 ? 2 : 4;
    final tile = GameTile(id: _newId(), value: value, row: cell[0], col: cell[1]);
    tiles.add(tile);
    return tile;
  }

  /// Computes what [direction] would do without touching the board.
  MoveOutcome computeMove(MoveDirection direction) {
    final steps = <TileStep>[];
    final merges = <MergeRecord>[];
    final absorbed = <int>[];
    var moved = false;
    var gained = 0;

    for (var line = 0; line < size; line++) {
      final lineTiles = tiles.where((tile) {
        return (direction == MoveDirection.left ||
                direction == MoveDirection.right)
            ? tile.row == line
            : tile.col == line;
      }).toList();

      lineTiles.sort((a, b) {
        switch (direction) {
          case MoveDirection.left:
            return a.col.compareTo(b.col);
          case MoveDirection.right:
            return b.col.compareTo(a.col);
          case MoveDirection.up:
            return a.row.compareTo(b.row);
          case MoveDirection.down:
            return b.row.compareTo(a.row);
        }
      });

      final groups = <_Group>[];
      for (final tile in lineTiles) {
        if (groups.isNotEmpty &&
            !groups.last.merged &&
            groups.last.value == tile.value) {
          groups.last.merged = true;
          groups.last.value *= 2;
          groups.last.members.add(tile);
          gained += groups.last.value;
        } else {
          groups.add(_Group(
            value: tile.value,
            merged: false,
            members: <GameTile>[tile],
          ));
        }
      }

      for (var index = 0; index < groups.length; index++) {
        final group = groups[index];
        final target = _cellFor(direction, line, index);

        for (final tile in group.members) {
          if (tile.row != target[0] || tile.col != target[1]) moved = true;
          steps.add(TileStep(tile.id, target[0], target[1]));
        }

        if (group.merged) {
          final absorbedIds =
              group.members.skip(1).map((tile) => tile.id).toList();
          if (absorbedIds.isNotEmpty) moved = true;
          merges.add(MergeRecord(
            survivorId: group.members.first.id,
            newValue: group.value,
            absorbedIds: absorbedIds,
          ));
          absorbed.addAll(absorbedIds);
        }
      }
    }

    return MoveOutcome(
      moved: moved,
      steps: steps,
      merges: merges,
      absorbedIds: absorbed,
      gainedScore: gained,
    );
  }

  List<int> _cellFor(MoveDirection direction, int line, int index) {
    switch (direction) {
      case MoveDirection.left:
        return <int>[line, index];
      case MoveDirection.right:
        return <int>[line, size - 1 - index];
      case MoveDirection.up:
        return <int>[index, line];
      case MoveDirection.down:
        return <int>[size - 1 - index, line];
    }
  }

  /// Applies the slide phase of [outcome].
  void applyPositions(MoveOutcome outcome) {
    final byId = <int, GameTile>{for (final tile in tiles) tile.id: tile};
    for (final step in outcome.steps) {
      final tile = byId[step.tileId];
      if (tile != null) {
        tile.row = step.row;
        tile.col = step.col;
      }
    }
  }

  /// Applies the merge phase of [outcome] and updates the score.
  void applyMerges(MoveOutcome outcome) {
    final removed = outcome.absorbedIds.toSet();
    tiles.removeWhere((tile) => removed.contains(tile.id));

    final byId = <int, GameTile>{for (final tile in tiles) tile.id: tile};
    for (final merge in outcome.merges) {
      final survivor = byId[merge.survivorId];
      if (survivor != null) survivor.value = merge.newValue;
    }

    score += outcome.gainedScore;
    if (!reachedWin && tiles.any((tile) => tile.value >= 2048)) {
      reachedWin = true;
    }
  }

  /// True while at least one move is still possible.
  bool canMove() {
    if (tiles.length < size * size) return true;
    final grid = valueGrid;
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        final value = grid[r][c];
        if (value == 0) return true;
        if (c + 1 < size && grid[r][c + 1] == value) return true;
        if (r + 1 < size && grid[r + 1][c] == value) return true;
      }
    }
    return false;
  }

  GameSnapshot snapshot() => GameSnapshot(
        values: valueGrid.map((row) => List<int>.from(row)).toList(),
        score: score,
        reachedWin: reachedWin,
        keepPlaying: keepPlaying,
      );

  void restore(GameSnapshot snapshot) {
    loadValues(
      snapshot.values,
      snapshot.score,
      snapshot.reachedWin,
      snapshot.keepPlaying,
    );
  }
}
