import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_storage.dart';
import '../utils/board_screen_guard.dart';

/// A placeable block shape: occupied offsets inside its own box plus a colour.
class _Piece {
  const _Piece({required this.cells, required this.color});

  /// Cell offsets, normalised so the top-left of the box is (0, 0).
  final List<List<int>> cells;

  /// Index into [_blockPalette].
  final int color;

  int get width {
    var maxCol = 0;
    for (final cell in cells) {
      maxCol = math.max(maxCol, cell[1]);
    }
    return maxCol + 1;
  }

  int get height {
    var maxRow = 0;
    for (final cell in cells) {
      maxRow = math.max(maxRow, cell[0]);
    }
    return maxRow + 1;
  }
}

/// All shapes that can appear in the tray.
const List<List<List<int>>> _shapePatterns = <List<List<int>>>[
  <List<int>>[<int>[0, 0]], // single block
  <List<int>>[<int>[0, 0], <int>[0, 1]], // 1 x 2
  <List<int>>[<int>[0, 0], <int>[1, 0]], // 2 x 1
  <List<int>>[<int>[0, 0], <int>[0, 1], <int>[0, 2]], // 1 x 3
  <List<int>>[<int>[0, 0], <int>[1, 0], <int>[2, 0]], // 3 x 1
  <List<int>>[<int>[0, 0], <int>[0, 1], <int>[0, 2], <int>[0, 3]], // 1 x 4
  <List<int>>[<int>[0, 0], <int>[1, 0], <int>[2, 0], <int>[3, 0]], // 4 x 1
  <List<int>>[<int>[0, 0], <int>[0, 1], <int>[1, 0], <int>[1, 1]], // square
  <List<int>>[<int>[0, 0], <int>[0, 1], <int>[1, 1], <int>[1, 2]], // step down
  <List<int>>[<int>[0, 1], <int>[0, 2], <int>[1, 0], <int>[1, 1]], // step up
  <List<int>>[<int>[0, 0], <int>[0, 1], <int>[0, 2], <int>[1, 1]], // tee
  <List<int>>[<int>[0, 0], <int>[1, 0], <int>[1, 1]], // small corner
  <List<int>>[<int>[0, 1], <int>[1, 0], <int>[1, 1]], // small corner
  <List<int>>[<int>[0, 0], <int>[0, 1], <int>[1, 1]], // small corner
];

/// Vibrant tile colours used across the board and the tray.
const List<Color> _blockPalette = <Color>[
  Color(0xFF4FC3F7),
  Color(0xFFFF8A65),
  Color(0xFF9575CD),
  Color(0xFF4DB6AC),
  Color(0xFFFFD54F),
  Color(0xFFF06292),
  Color(0xFF81C784),
  Color(0xFF64B5F6),
];

const Color _pageBg = Color(0xFF0E1016);
const Color _boardBg = Color(0xFF141A26);
const Color _emptyCell = Color(0xFF1B2130);
const Color _trayBg = Color(0xFF161C28);

/// Offline Block Blast: drop shapes on an 8x8 grid and clear full lines.
///
/// [BlockBlastScreen.isAlibiMode] builds a realistic mid-game board right away
/// and keeps the saved stats in step, so a quick-switch launch looks like a
/// game already in progress.
class BlockBlastScreen extends StatefulWidget {
  const BlockBlastScreen({super.key, this.isAlibiMode = false});

  final bool isAlibiMode;

  @override
  State<BlockBlastScreen> createState() => _BlockBlastScreenState();
}

class _BlockBlastScreenState extends State<BlockBlastScreen>
    with WidgetsBindingObserver, BoardScreenGuard<BlockBlastScreen> {
  static const int _size = 8;
  static const double _boardPaddingRatio = 0.03;
  static const double _boardGapRatio = 0.03;

  final math.Random _rng = math.Random();

  late List<List<int>> _board;
  List<_Piece?> _tray = <_Piece?>[];

  int _score = 0;
  int _best = 0;
  int? _selected;
  bool _gameOver = false;
  String? _flashText;

  @override
  void initState() {
    super.initState();
    _startBoard();
    if (widget.isAlibiMode) {
      _syncAlibiStats();
    } else {
      _loadBest();
    }
  }

  // ------------------------------------------------------------- board setup

  void _startBoard() {
    _selected = null;
    _gameOver = false;
    _flashText = null;
    if (widget.isAlibiMode) {
      _generateAlibiBoard();
    } else {
      _board = List<List<int>>.generate(
        _size,
        (_) => List<int>.filled(_size, 0),
      );
      _tray = <_Piece?>[_randomPiece(), _randomPiece(), _randomPiece()];
      _score = 0;
    }
  }

  Future<void> _loadBest() async {
    final best = await AppStorage.readBlockBlastBest();
    if (!mounted) return;
    setState(() => _best = best);
  }

  Future<void> _syncAlibiStats() async {
    final storedBest = await AppStorage.readBlockBlastBest();
    if (_best > storedBest) {
      await AppStorage.saveBlockBlastBest(_best);
    }
    await AppStorage.bumpBlockBlastGames();
  }

  /// Builds a believable mid-game position that is never an instant game over.
  void _generateAlibiBoard() {
    _board = List<List<int>>.generate(
      _size,
      (_) => List<int>.filled(_size, 0),
    );

    final targetFilled = 23 + _rng.nextInt(10); // 23-32 cells: about 36% - 50%
    final spots = <List<int>>[];
    for (var r = 0; r < _size; r++) {
      for (var c = 0; c < _size; c++) {
        spots.add(<int>[r, c]);
      }
    }
    spots.shuffle(_rng);
    for (var i = 0; i < targetFilled; i++) {
      final spot = spots[i];
      _board[spot[0]][spot[1]] = 1 + _rng.nextInt(_blockPalette.length);
    }

    _breakCompletedLines();
    _score = 640 + _rng.nextInt(2480 - 640 + 1);
    _best = _score;
    _tray = _buildSafeTray();
  }

  /// Removes a stray cell from any line that got filled while scattering.
  void _breakCompletedLines() {
    for (var r = 0; r < _size; r++) {
      if (_board[r].every((value) => value != 0)) {
        _board[r][_rng.nextInt(_size)] = 0;
      }
    }
    for (var c = 0; c < _size; c++) {
      var full = true;
      for (var r = 0; r < _size; r++) {
        if (_board[r][c] == 0) {
          full = false;
          break;
        }
      }
      if (full) {
        _board[_rng.nextInt(_size)][c] = 0;
      }
    }
  }

  /// Builds a tray where at least two pieces can be placed right away.
  List<_Piece?> _buildSafeTray() {
    final tray = <_Piece?>[_randomPiece(), _randomPiece(), _randomPiece()];
    var placeable = tray.where((piece) => _canPlaceAnywhere(piece!)).length;
    var guard = 0;
    while (placeable < 2 && guard < 12) {
      final index = tray.indexWhere((piece) => !_canPlaceAnywhere(piece!));
      if (index == -1) break;
      tray[index] = _dotPiece();
      placeable = tray.where((piece) => _canPlaceAnywhere(piece!)).length;
      guard++;
    }
    return tray;
  }

  _Piece _randomPiece() {
    final pattern = _shapePatterns[_rng.nextInt(_shapePatterns.length)];
    return _Piece(cells: pattern, color: _rng.nextInt(_blockPalette.length));
  }

  _Piece _dotPiece() => _Piece(
        cells: const <List<int>>[<int>[0, 0]],
        color: _rng.nextInt(_blockPalette.length),
      );

  // ---------------------------------------------------------------- gameplay

  void _selectTray(int index) {
    if (_tray[index] == null) return;
    setState(() => _selected = _selected == index ? null : index);
  }

  void _onBoardTap(TapDownDetails details, double side) {
    final selected = _selected;
    if (selected == null || _gameOver) return;
    if (_tray[selected] == null) return;

    final padding = side * _boardPaddingRatio;
    final gap = side * _boardGapRatio;
    final cell = (side - padding * 2 - gap * (_size - 1)) / _size;
    final col = ((details.localPosition.dx - padding) / (cell + gap)).floor();
    final row = ((details.localPosition.dy - padding) / (cell + gap)).floor();
    if (row < 0 || row >= _size || col < 0 || col >= _size) return;

    _tryPlace(selected, row, col);
  }

  Future<void> _tryPlace(int trayIndex, int anchorRow, int anchorCol) async {
    final piece = _tray[trayIndex];
    if (piece == null || !_canPlace(piece, anchorRow, anchorCol)) return;

    var flash = '';
    setState(() {
      for (final cell in piece.cells) {
        _board[anchorRow + cell[0]][anchorCol + cell[1]] = piece.color + 1;
      }
      _score += piece.cells.length;
      _tray[trayIndex] = null;
      _selected = null;

      final cleared = _clearCompletedLines();
      if (cleared > 0) {
        final gained = _clearScore(cleared);
        _score += gained;
        flash = cleared > 1 ? 'COMBO x$cleared   +$gained' : '+$gained';
        _flashText = flash;
      }

      if (_tray.every((entry) => entry == null)) {
        _tray = <_Piece?>[_randomPiece(), _randomPiece(), _randomPiece()];
      }
      if (_score > _best) _best = _score;
      if (!_hasAnyMove()) _gameOver = true;
    });

    if (flash.isNotEmpty) _scheduleFlashClear();
    if (!widget.isAlibiMode) {
      await AppStorage.saveBlockBlastBest(_best);
    }
    if (_gameOver && mounted) {
      await _showGameOver();
    }
  }

  /// Clears every full row and column, returning how many lines were removed.
  int _clearCompletedLines() {
    final rows = <int>[];
    final cols = <int>[];
    for (var r = 0; r < _size; r++) {
      if (_board[r].every((value) => value != 0)) rows.add(r);
    }
    for (var c = 0; c < _size; c++) {
      var full = true;
      for (var r = 0; r < _size; r++) {
        if (_board[r][c] == 0) {
          full = false;
          break;
        }
      }
      if (full) cols.add(c);
    }

    for (final r in rows) {
      for (var c = 0; c < _size; c++) {
        _board[r][c] = 0;
      }
    }
    for (final c in cols) {
      for (var r = 0; r < _size; r++) {
        _board[r][c] = 0;
      }
    }
    return rows.length + cols.length;
  }

  /// Combo-friendly score: more lines cleared at once pays much more.
  int _clearScore(int lines) => 30 * lines + 20 * lines * (lines - 1);

  bool _canPlace(_Piece piece, int anchorRow, int anchorCol) {
    for (final cell in piece.cells) {
      final r = anchorRow + cell[0];
      final c = anchorCol + cell[1];
      if (r < 0 || r >= _size || c < 0 || c >= _size) return false;
      if (_board[r][c] != 0) return false;
    }
    return true;
  }

  bool _canPlaceAnywhere(_Piece piece) {
    for (var r = 0; r < _size; r++) {
      for (var c = 0; c < _size; c++) {
        if (_canPlace(piece, r, c)) return true;
      }
    }
    return false;
  }

  bool _hasAnyMove() {
    for (final piece in _tray) {
      if (piece != null && _canPlaceAnywhere(piece)) return true;
    }
    return false;
  }

  void _scheduleFlashClear() {
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _flashText = null);
    });
  }

  Future<void> _restart() async {
    setState(_startBoard);
    if (widget.isAlibiMode) {
      await _syncAlibiStats();
    } else {
      await AppStorage.saveBlockBlastBest(_best);
    }
  }

  Future<void> _showGameOver() async {
    final again = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('No more moves'),
        content: Text('Final score: $_score\nBest score: $_best'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Play again'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (again == true) await _restart();
  }

  // ------------------------------------------------------------------- ui

  @override
  Widget build(BuildContext context) {
    return guardBoard(
      Scaffold(
        backgroundColor: _pageBg,
        appBar: AppBar(
          backgroundColor: _boardBg,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: handleBoardBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: const Text(
            'Block Blast',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: <Widget>[
            IconButton(
              tooltip: 'Restart',
              onPressed: _restart,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              children: <Widget>[
                _buildScoreRow(),
                const SizedBox(height: 14),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: _buildBoard(),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(height: 96, child: _buildTray()),
                const SizedBox(height: 12),
                _buildRestartButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScoreRow() {
    return Row(
      children: <Widget>[
        Expanded(child: _StatCard(label: 'SCORE', value: _score)),
        const SizedBox(width: 12),
        Expanded(child: _StatCard(label: 'BEST', value: math.max(_best, _score))),
      ],
    );
  }

  Widget _buildBoard() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final padding = side * _boardPaddingRatio;
        final gap = side * _boardGapRatio;
        final cell = (side - padding * 2 - gap * (_size - 1)) / _size;
        final radius = cell * 0.24;

        final cells = <Widget>[];
        for (var r = 0; r < _size; r++) {
          for (var c = 0; c < _size; c++) {
            final value = _board[r][c];
            final color =
                value == 0 ? _emptyCell : _blockPalette[(value - 1) % _blockPalette.length];
            cells.add(Positioned(
              left: padding + c * (cell + gap),
              top: padding + r * (cell + gap),
              width: cell,
              height: cell,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: value == 0
                      ? null
                      : <BoxShadow>[
                          BoxShadow(
                            color: color.withValues(alpha: 0.35),
                            blurRadius: cell * 0.28,
                          ),
                        ],
                ),
              ),
            ));
          }
        }

        if (_flashText != null) {
          cells.add(Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Text(
                  _flashText!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: side * 0.07,
                    fontWeight: FontWeight.w900,
                    shadows: const <Shadow>[
                      Shadow(color: Colors.black87, blurRadius: 12),
                    ],
                  ),
                ),
              ),
            ),
          ));
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _onBoardTap(details, side),
          child: SizedBox(
            width: side,
            height: side,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _boardBg,
                borderRadius: BorderRadius.circular(side * 0.05),
              ),
              child: Stack(children: cells),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTray() {
    return Row(
      children: List<Widget>.generate(3, (index) {
        final piece = _tray[index];
        final selected = _selected == index;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: GestureDetector(
              onTap: piece == null ? null : () => _selectTray(index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFF23304A) : _trayBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected
                        ? _blockPalette[(piece?.color ?? 0) % _blockPalette.length]
                        : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: piece == null
                    ? const SizedBox.shrink()
                    : Center(child: _buildPiecePreview(piece)),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPiecePreview(_Piece piece) {
    const double unit = 16;
    final width = piece.width * unit;
    final height = piece.height * unit;
    final color = _blockPalette[piece.color % _blockPalette.length];

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: piece.cells.map((cell) {
          return Positioned(
            left: cell[1] * unit,
            top: cell[0] * unit,
            width: unit - 3,
            height: unit - 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRestartButton() {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF3D5AFE),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: _gameOver ? _restart : null,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text(
          'Restart',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      decoration: BoxDecoration(
        color: _boardBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$value',
            style: const TextStyle(
              color: Color(0xFF64B5F6),
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
