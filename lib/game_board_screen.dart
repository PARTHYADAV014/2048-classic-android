import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_storage.dart';
import 'board_theme.dart';
import 'game_engine.dart';
import 'home_screen.dart';
import 'system_guard.dart';

/// The playable 2048 board.
///
/// [GameBoardScreen.isAlibiMode] selects the quick-switch launch path: the
/// board is built synchronously with a realistic mid-game position and nothing
/// is written to storage, so a real saved game is never touched.
class GameBoardScreen extends StatefulWidget {
  const GameBoardScreen({super.key, this.isAlibiMode = false});

  final bool isAlibiMode;

  @override
  State<GameBoardScreen> createState() => _GameBoardScreenState();
}

class _GameBoardScreenState extends State<GameBoardScreen>
    with WidgetsBindingObserver {
  static const Duration _slideDuration = Duration(milliseconds: 110);

  final GameEngine _engine = GameEngine();
  final math.Random _rng = math.Random();

  GameSnapshot? _undoSnapshot;
  BoardTheme _theme = classicTheme;
  int _best = 0;
  bool _busy = false;
  bool _gameOver = false;
  bool _winDialogShown = false;
  Offset _drag = Offset.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _theme = currentBoardTheme.value;
    currentBoardTheme.addListener(_onThemeChanged);

    if (widget.isAlibiMode) {
      _engine.startAlibiBoard();
      _best = _engine.score + 500 + _rng.nextInt(1701);
      // Keep the saved stats in step with the freshly generated board.
      _syncAlibiStats(_best);
    } else {
      _loadSavedOrStartNew();
    }

    // When the screen is already in front (e.g. entered straight from a shake
    // or the dot trigger), drop the secure window right away.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _scheduleSecureOff();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    currentBoardTheme.removeListener(_onThemeChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back to the front (unlock, home-button return) clears the secure
    // window shortly after, so the board view is normal again.
    if (state == AppLifecycleState.resumed) {
      _scheduleSecureOff();
    }
  }

  void _scheduleSecureOff() {
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (mounted) SystemGuard.disableSecure();
    });
  }

  /// Raises the stored best score and game counter for a quick-switch board.
  Future<void> _syncAlibiStats(int alibiBest) async {
    final storedBest = await AppStorage.readBestScore();
    if (alibiBest > storedBest) {
      await AppStorage.saveBestScore(alibiBest);
    }
    await AppStorage.bumpGamesPlayed();
  }

  void _onThemeChanged() {
    if (mounted) setState(() => _theme = currentBoardTheme.value);
  }

  Future<void> _loadSavedOrStartNew() async {
    final saved = await AppStorage.readGame();
    final best = await AppStorage.readBestScore();
    if (!mounted) return;

    setState(() {
      _best = best;
      if (saved != null) {
        _engine.loadValues(
          saved.board,
          saved.score,
          saved.reachedWin,
          saved.keepPlaying,
        );
        _gameOver = !_engine.canMove();
      } else {
        _engine.startNew();
      }
    });
  }

  // ---------------------------------------------------------------- gameplay

  Future<void> _handleMove(MoveDirection direction) async {
    if (_busy || _gameOver) return;

    final outcome = _engine.computeMove(direction);
    if (!outcome.moved) return;

    _undoSnapshot = _engine.snapshot();
    _engine.applyPositions(outcome);
    setState(() => _busy = true);

    await Future<void>.delayed(_slideDuration);
    if (!mounted) return;

    _engine.applyMerges(outcome);
    _engine.spawnTile();
    setState(() => _busy = false);

    await _persist();
    await _evaluateBoardState();
  }

  Future<void> _evaluateBoardState() async {
    if (_engine.reachedWin && !_engine.keepPlaying && !_winDialogShown) {
      _winDialogShown = true;
      await _showWinDialog();
      return;
    }
    if (!_engine.canMove()) {
      setState(() => _gameOver = true);
      await _persist();
      if (mounted) await _showGameOverDialog();
    }
  }

  Future<void> _persist() async {
    if (widget.isAlibiMode) return;

    if (_engine.score > _best) {
      setState(() => _best = _engine.score);
    }
    await AppStorage.saveGame(
      board: _engine.valueGrid,
      score: _engine.score,
      best: _best,
      reachedWin: _engine.reachedWin,
      keepPlaying: _engine.keepPlaying,
    );
  }

  void _undo() {
    final snapshot = _undoSnapshot;
    if (snapshot == null || _busy) return;
    setState(() {
      _engine.restore(snapshot);
      _undoSnapshot = null;
      _gameOver = false;
    });
    _persist();
  }

  Future<void> _startNewGame() async {
    setState(() {
      _engine.startNew();
      _undoSnapshot = null;
      _gameOver = false;
      _winDialogShown = false;
    });
    await _persist();
  }

  // ------------------------------------------------------------------ swipe

  void _onPanStart(DragStartDetails details) => _drag = Offset.zero;

  void _onPanUpdate(DragUpdateDetails details) => _drag += details.delta;

  void _onPanEnd(DragEndDetails details) {
    final dx = _drag.dx;
    final dy = _drag.dy;
    _drag = Offset.zero;

    const double threshold = 18;
    if (dx.abs() < threshold && dy.abs() < threshold) return;

    if (dx.abs() > dy.abs()) {
      _handleMove(dx > 0 ? MoveDirection.right : MoveDirection.left);
    } else {
      _handleMove(dy > 0 ? MoveDirection.down : MoveDirection.up);
    }
  }

  // --------------------------------------------------------------- dialogs

  Future<void> _showWinDialog() async {
    final keepPlaying = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('You win!'),
        content: const Text('You reached 2048. Keep going for a higher score?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('New game'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keep playing'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (keepPlaying == true) {
      setState(() => _engine.keepPlaying = true);
      await _persist();
    } else {
      await _startNewGame();
    }
  }

  Future<void> _showGameOverDialog() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Game over'),
        content: Text('No moves left. Score: ${_engine.score}'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _startNewGame();
            },
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------- ui

  /// Handles both the app-bar back button and the system back gesture.
  ///
  /// After a quick-switch launch the stack holds only this screen, so there is
  /// nothing to pop; in that case we swap this route for the home screen
  /// instead of leaving a blank/black window behind.
  void _handleBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: _theme.pageBackground,
        appBar: AppBar(
          backgroundColor: _theme.boardBackground,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: _handleBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(
            widget.isAlibiMode ? '2048' : '2048 Classic',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: <Widget>[
            IconButton(
              tooltip: 'New game',
              onPressed: _startNewGame,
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
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: _onPanStart,
                    onPanUpdate: _onPanUpdate,
                    onPanEnd: _onPanEnd,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: _buildBoard(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _buildControls(),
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
        Expanded(
          child: _ScoreCard(
            label: 'SCORE',
            value: _engine.score,
            background: _theme.boardBackground,
            accent: _theme.accent,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _ScoreCard(
            label: 'BEST',
            value: math.max(_best, _engine.score),
            background: _theme.boardBackground,
            accent: _theme.accent,
          ),
        ),
      ],
    );
  }

  Widget _buildControls() {
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _undoSnapshot == null ? null : _undo,
            icon: const Icon(Icons.undo_rounded),
            label: const Text('Undo'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: _startNewGame,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('New game'),
          ),
        ),
      ],
    );
  }

  Widget _buildBoard() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final padding = side * 0.03;
        final gap = side * 0.03;
        final cell = (side - padding * 2 - gap * 3) / 4;
        final radius = cell * 0.14;

        final cells = <Widget>[];
        for (var r = 0; r < GameEngine.size; r++) {
          for (var c = 0; c < GameEngine.size; c++) {
            cells.add(Positioned(
              left: padding + c * (cell + gap),
              top: padding + r * (cell + gap),
              width: cell,
              height: cell,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _theme.emptyCell,
                  borderRadius: BorderRadius.circular(radius),
                ),
              ),
            ));
          }
        }

        for (final tile in _engine.tiles) {
          cells.add(_buildTile(tile, cell, gap, padding, radius));
        }

        return SizedBox(
          width: side,
          height: side,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _theme.boardBackground,
              borderRadius: BorderRadius.circular(side * 0.035),
            ),
            child: Stack(children: cells),
          ),
        );
      },
    );
  }

  Widget _buildTile(
    GameTile tile,
    double cell,
    double gap,
    double padding,
    double radius,
  ) {
    return AnimatedPositioned(
      key: ValueKey<int>(tile.id),
      duration: _slideDuration,
      curve: Curves.easeOut,
      left: padding + tile.col * (cell + gap),
      top: padding + tile.row * (cell + gap),
      width: cell,
      height: cell,
      child: TweenAnimationBuilder<double>(
        key: ValueKey<String>('${tile.id}-${tile.value}'),
        tween: Tween<double>(begin: 0.74, end: 1),
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: _tileBody(tile.value, cell, radius),
      ),
    );
  }

  Widget _tileBody(int value, double cell, double radius) {
    final color = _theme.tileColor(value);
    final digits = value.toString().length;

    final double fontSize;
    if (digits <= 2) {
      fontSize = cell * 0.44;
    } else if (digits == 3) {
      fontSize = cell * 0.35;
    } else if (digits == 4) {
      fontSize = cell * 0.28;
    } else {
      fontSize = cell * 0.23;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: _theme.glow
            ? <BoxShadow>[
                BoxShadow(
                  color: color.withValues(alpha: 0.6),
                  blurRadius: cell * 0.35,
                  spreadRadius: cell * 0.02,
                ),
              ]
            : null,
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: EdgeInsets.all(cell * 0.1),
            child: Text(
              '$value',
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                color: _theme.tileTextColor(value),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.label,
    required this.value,
    required this.background,
    required this.accent,
  });

  final String label;
  final int value;
  final Color background;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$value',
            style: TextStyle(
              color: accent,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
