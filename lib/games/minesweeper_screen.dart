import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_storage.dart';
import '../utils/board_screen_guard.dart';

/// Colour for each revealed number, index 0 = "1".
const List<Color> _numberColors = <Color>[
  Color(0xFF64B5F6), // 1
  Color(0xFF66BB6A), // 2
  Color(0xFFEF5350), // 3
  Color(0xFFAB47BC), // 4
  Color(0xFFFFA726), // 5
  Color(0xFF26C6DA), // 6
  Color(0xFFF06292), // 7
  Color(0xFFBDBDBD), // 8
];

const Color _pageBg = Color(0xFF0E1016);
const Color _boardBg = Color(0xFF141A26);
const Color _coveredCell = Color(0xFF2A3347);
const Color _revealedCell = Color(0xFF1B2130);
const Color _flagColor = Color(0xFFFF5252);
const Color _accent = Color(0xFF3D5AFE);

/// Offline Minesweeper: a 9x9 field holding 10 mines.
///
/// Normal play is the classic game with first-tap safety. When
/// [MinesweeperScreen.isAlibiMode] is on, a valid field is generated and a
/// realistic mid-game position is shown right away: a big contiguous region is
/// already revealed, a few flags sit on real mines and the timer is already
/// running from a believable elapsed time.
class MinesweeperScreen extends StatefulWidget {
  const MinesweeperScreen({super.key, this.isAlibiMode = false});

  final bool isAlibiMode;

  @override
  State<MinesweeperScreen> createState() => _MinesweeperScreenState();
}

class _MinesweeperScreenState extends State<MinesweeperScreen>
    with WidgetsBindingObserver, BoardScreenGuard<MinesweeperScreen> {
  static const int _size = 9;
  static const int _mineCount = 10;

  final math.Random _rng = math.Random();

  late List<List<bool>> _mine;
  late List<List<int>> _count;
  late List<List<bool>> _open;
  late List<List<bool>> _flag;

  bool _minesPlaced = false;
  bool _flagMode = false;
  bool _gameOver = false;
  bool _cleared = false;

  int _elapsed = 0;
  int _best = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _newGame();
    _loadBest();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadBest() async {
    final best = await AppStorage.readMinesweeperBest();
    if (!mounted) return;
    setState(() => _best = best);
  }

  // ------------------------------------------------------------- board setup

  void _newGame() {
    _mine = List<List<bool>>.generate(
      _size,
      (_) => List<bool>.filled(_size, false),
    );
    _count = List<List<int>>.generate(
      _size,
      (_) => List<int>.filled(_size, 0),
    );
    _open = List<List<bool>>.generate(
      _size,
      (_) => List<bool>.filled(_size, false),
    );
    _flag = List<List<bool>>.generate(
      _size,
      (_) => List<bool>.filled(_size, false),
    );

    _minesPlaced = false;
    _flagMode = false;
    _gameOver = false;
    _cleared = false;
    _elapsed = 0;
    _ticker?.cancel();
    _ticker = null;

    if (widget.isAlibiMode) {
      _scatterMines();
      _buildCounts();
      _minesPlaced = true;
      _preReveal();
      // 01:15 - 03:40, as if the game has been running for a while.
      _elapsed = 75 + _rng.nextInt(220 - 75 + 1);
      _startTicker();
    }
  }

  bool _inBounds(int r, int c) => r >= 0 && r < _size && c >= 0 && c < _size;

  void _scatterMines() {
    final spots = <List<int>>[];
    for (var r = 0; r < _size; r++) {
      for (var c = 0; c < _size; c++) {
        spots.add(<int>[r, c]);
      }
    }
    spots.shuffle(_rng);
    for (var i = 0; i < _mineCount; i++) {
      _mine[spots[i][0]][spots[i][1]] = true;
    }
  }

  void _buildCounts() {
    for (var r = 0; r < _size; r++) {
      for (var c = 0; c < _size; c++) {
        var total = 0;
        for (var dr = -1; dr <= 1; dr++) {
          for (var dc = -1; dc <= 1; dc++) {
            if (dr == 0 && dc == 0) continue;
            final nr = r + dr;
            final nc = c + dc;
            if (_inBounds(nr, nc) && _mine[nr][nc]) total++;
          }
        }
        _count[r][c] = total;
      }
    }
  }

  /// First-tap safety: mines avoid the tapped cell and its eight neighbours.
  void _placeMinesSafely(int safeRow, int safeCol) {
    final blocked = <String>{};
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        final nr = safeRow + dr;
        final nc = safeCol + dc;
        if (_inBounds(nr, nc)) blocked.add('$nr,$nc');
      }
    }
    final spots = <List<int>>[];
    for (var r = 0; r < _size; r++) {
      for (var c = 0; c < _size; c++) {
        if (!blocked.contains('$r,$c')) spots.add(<int>[r, c]);
      }
    }
    spots.shuffle(_rng);
    for (var i = 0; i < _mineCount && i < spots.length; i++) {
      _mine[spots[i][0]][spots[i][1]] = true;
    }
    _buildCounts();
    _minesPlaced = true;
  }

  /// Opens a contiguous mid-game region: 30% - 50% of the safe cells.
  void _preReveal() {
    final safeTotal = _size * _size - _mineCount; // 71
    final minCells = (safeTotal * 0.30).round(); // 21
    final maxCells = (safeTotal * 0.50).round(); // 36
    final target = minCells + _rng.nextInt(maxCells - minCells + 1);

    var seedRow = 3 + _rng.nextInt(3);
    var seedCol = 3 + _rng.nextInt(3);
    var seedGuard = 0;
    while (_mine[seedRow][seedCol] && seedGuard < 40) {
      seedRow = 3 + _rng.nextInt(3);
      seedCol = 3 + _rng.nextInt(3);
      seedGuard++;
    }

    final region = <List<int>>[<int>[seedRow, seedCol]];
    final seen = <String>{'$seedRow,$seedCol'};

    var grow = 0;
    while (region.length < target && grow < 800) {
      grow++;
      final candidates = <List<int>>[];
      for (final cell in region) {
        for (var dr = -1; dr <= 1; dr++) {
          for (var dc = -1; dc <= 1; dc++) {
            final nr = cell[0] + dr;
            final nc = cell[1] + dc;
            if (!_inBounds(nr, nc)) continue;
            if (_mine[nr][nc]) continue;
            final key = '$nr,$nc';
            if (seen.contains(key)) continue;
            candidates.add(<int>[nr, nc]);
          }
        }
      }
      if (candidates.isEmpty) break;
      candidates.shuffle(_rng);
      final pick = candidates.first;
      seen.add('${pick[0]},${pick[1]}');
      region.add(pick);
    }

    for (final cell in region) {
      _open[cell[0]][cell[1]] = true;
    }

    // 2-4 accurate flags, preferring mines beside the revealed region.
    final mines = <List<int>>[];
    for (var r = 0; r < _size; r++) {
      for (var c = 0; c < _size; c++) {
        if (_mine[r][c]) mines.add(<int>[r, c]);
      }
    }
    final near = mines.where((m) => _hasOpenNeighbour(m[0], m[1])).toList();
    final pool = near.length >= 2 ? near : mines;
    pool.shuffle(_rng);
    final flags = 2 + _rng.nextInt(3); // 2 - 4
    for (var i = 0; i < flags && i < pool.length; i++) {
      _flag[pool[i][0]][pool[i][1]] = true;
    }
  }

  bool _hasOpenNeighbour(int r, int c) {
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        final nr = r + dr;
        final nc = c + dc;
        if (_inBounds(nr, nc) && _open[nr][nc]) return true;
      }
    }
    return false;
  }

  // --------------------------------------------------------------- gameplay

  void _onCellTap(int r, int c) {
    if (_gameOver || _cleared || _open[r][c]) return;
    if (_flagMode) {
      _toggleFlag(r, c);
      return;
    }
    _dig(r, c);
  }

  void _dig(int r, int c) {
    if (_flag[r][c]) return;

    if (!_minesPlaced) {
      _placeMinesSafely(r, c);
      _startTicker();
    }

    if (_mine[r][c]) {
      setState(() {
        _gameOver = true;
        for (var rr = 0; rr < _size; rr++) {
          for (var cc = 0; cc < _size; cc++) {
            if (_mine[rr][cc]) _open[rr][cc] = true;
          }
        }
      });
      _stopTicker();
      unawaited(_showEndDialog(
        title: 'Boom! Mine hit',
        message: 'You hit a mine after ${_formatTime(_elapsed)}.',
      ));
      return;
    }

    setState(() => _floodReveal(r, c));
    _checkCleared();
  }

  /// Opens the tapped cell; an empty cell spreads to its neighbours.
  void _floodReveal(int r, int c) {
    final stack = <List<int>>[<int>[r, c]];
    while (stack.isNotEmpty) {
      final cell = stack.removeLast();
      final cr = cell[0];
      final cc = cell[1];
      if (_open[cr][cc] || _flag[cr][cc]) continue;
      _open[cr][cc] = true;
      if (_count[cr][cc] != 0) continue;
      for (var dr = -1; dr <= 1; dr++) {
        for (var dc = -1; dc <= 1; dc++) {
          final nr = cr + dr;
          final nc = cc + dc;
          if (_inBounds(nr, nc) && !_open[nr][nc] && !_flag[nr][nc]) {
            stack.add(<int>[nr, nc]);
          }
        }
      }
    }
  }

  void _toggleFlag(int r, int c) {
    if (_open[r][c]) return;
    setState(() => _flag[r][c] = !_flag[r][c]);
    _checkCleared();
  }

  void _checkCleared() {
    if (_cleared || _gameOver) return;
    for (var r = 0; r < _size; r++) {
      for (var c = 0; c < _size; c++) {
        if (!_mine[r][c] && !_open[r][c]) return;
      }
    }
    _cleared = true;
    _stopTicker();
    unawaited(_finishCleared());
  }

  Future<void> _finishCleared() async {
    if (!widget.isAlibiMode) {
      final best = await AppStorage.readMinesweeperBest();
      if (best == 0 || _elapsed < best) {
        await AppStorage.saveMinesweeperBest(_elapsed);
        if (mounted) setState(() => _best = _elapsed);
      }
    }
    if (!mounted) return;
    await _showEndDialog(
      title: 'Field cleared!',
      message: 'Time: ${_formatTime(_elapsed)}\nBest: $_bestLabel',
    );
  }

  Future<void> _showEndDialog({
    required String title,
    required String message,
  }) async {
    final again = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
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
    if (again == true) _restart();
  }

  // ------------------------------------------------------------------ timer

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed++);
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  String _formatTime(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }

  String get _bestLabel => _best <= 0 ? '--:--' : _formatTime(_best);

  int get _minesLeft => _mineCount - _flagsUsed;

  int get _flagsUsed {
    var total = 0;
    for (var r = 0; r < _size; r++) {
      for (var c = 0; c < _size; c++) {
        if (_flag[r][c]) total++;
      }
    }
    return total;
  }

  void _restart() => setState(_newGame);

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
            'Minesweeper',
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
                _buildStats(),
                const SizedBox(height: 12),
                _buildModeButton(),
                const SizedBox(height: 14),
                Expanded(
                  child: Center(
                    child: AspectRatio(aspectRatio: 1, child: _buildBoard()),
                  ),
                ),
                const SizedBox(height: 14),
                _buildRestartButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStats() {
    return Row(
      children: <Widget>[
        Expanded(
          child: _StatChip(
            label: 'MINES',
            value: '$_minesLeft',
            accent: _flagColor,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatChip(
            label: 'BEST',
            value: _bestLabel,
            accent: const Color(0xFF64B5F6),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatChip(
            label: 'TIME',
            value: _formatTime(_elapsed),
            accent: const Color(0xFF81C784),
          ),
        ),
      ],
    );
  }

  Widget _buildModeButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: _flagMode ? const Color(0xFFFF7043) : _accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: () => setState(() => _flagMode = !_flagMode),
        icon: Icon(_flagMode ? Icons.flag_rounded : Icons.touch_app_rounded),
        label: Text(
          _flagMode ? 'Mode: Flag — tap to flag' : 'Mode: Dig — tap to open',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _buildBoard() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _boardBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _size,
            mainAxisSpacing: 3,
            crossAxisSpacing: 3,
          ),
          itemCount: _size * _size,
          itemBuilder: (context, index) {
            final r = index ~/ _size;
            final c = index % _size;
            return _buildCell(r, c);
          },
        ),
      ),
    );
  }

  Widget _buildCell(int r, int c) {
    final open = _open[r][c];
    final flagged = _flag[r][c];
    final mine = _mine[r][c];

    var background = _coveredCell;
    Widget content = const SizedBox.shrink();

    if (open && mine) {
      background = const Color(0xFF8E2A2A);
      content = _buildMineDot();
    } else if (open) {
      background = _revealedCell;
      final value = _count[r][c];
      if (value > 0) {
        content = Text(
          '$value',
          style: TextStyle(
            color: _numberColors[value - 1],
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        );
      }
    } else if (flagged) {
      content = const Icon(Icons.flag_rounded, color: _flagColor, size: 18);
    }

    return GestureDetector(
      onTap: () => _onCellTap(r, c),
      onLongPress: () => _toggleFlag(r, c),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(child: content),
      ),
    );
  }

  Widget _buildMineDot() {
    return Container(
      width: 16,
      height: 16,
      decoration: const BoxDecoration(
        color: Color(0xFF11151C),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Container(
          width: 5,
          height: 5,
          decoration: const BoxDecoration(
            color: Colors.white70,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  Widget _buildRestartButton() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: _accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: _restart,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text(
          'Restart',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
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
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
