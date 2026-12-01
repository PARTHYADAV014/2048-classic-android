import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_storage.dart';
import '../utils/board_screen_guard.dart';

/// Liquid colours used for the tubes.
const List<Color> _liquidPalette = <Color>[
  Color(0xFFE53935),
  Color(0xFF1E88E5),
  Color(0xFF43A047),
  Color(0xFFFDD835),
  Color(0xFF8E24AA),
  Color(0xFFFF7043),
  Color(0xFF00ACC1),
  Color(0xFFD81B60),
];

const Color _pageBg = Color(0xFF0E1016);
const Color _tubeBg = Color(0xFF12161F);
const Color _tubeBorder = Color(0xFF28313F);
const Color _tubeSelected = Color(0xFF64B5F6);

/// Offline Water Sort: pour coloured layers until every tube holds one colour.
///
/// [WaterSortScreen.isAlibiMode] opens straight on a realistic mid-game level
/// (partly sorted tubes with moves ready) and keeps the saved level in step.
class WaterSortScreen extends StatefulWidget {
  const WaterSortScreen({super.key, this.isAlibiMode = false});

  final bool isAlibiMode;

  @override
  State<WaterSortScreen> createState() => _WaterSortScreenState();
}

class _WaterSortScreenState extends State<WaterSortScreen>
    with WidgetsBindingObserver, BoardScreenGuard<WaterSortScreen> {
  static const int _capacity = 4;
  static const double _tubeHeight = 152;

  final math.Random _rng = math.Random();

  List<List<int>> _tubes = <List<int>>[];
  final List<List<List<int>>> _history = <List<List<int>>>[];

  int _level = 1;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final saved = await AppStorage.readWaterSortLevel();
    if (!mounted) return;

    if (widget.isAlibiMode) {
      // A believable level that is already in progress.
      final level = saved > 5 ? saved : 18 + _rng.nextInt(42 - 18 + 1);
      setState(() {
        _level = level;
        _tubes = _buildAlibiLevel(level);
        _history.clear();
        _selected = null;
      });
      await AppStorage.saveWaterSortLevel(level);
    } else {
      final level = saved < 1 ? 1 : saved;
      setState(() {
        _level = level;
        _tubes = _buildLevel(level);
        _history.clear();
        _selected = null;
      });
    }
  }

  // ------------------------------------------------------------- generation

  int _colorCountFor(int level) => level <= 5 ? 5 : 6;

  /// Deals a fresh solvable level: each colour fills a tube, then two empties.
  List<List<int>> _buildLevel(int level) {
    final rng = math.Random(level * 7919 + 17);
    final colorCount = _colorCountFor(level);

    final pool = <int>[];
    for (var c = 0; c < colorCount; c++) {
      pool.addAll(List<int>.filled(_capacity, c));
    }
    pool.shuffle(rng);

    final tubes = <List<int>>[];
    for (var i = 0; i < colorCount; i++) {
      tubes.add(pool.sublist(i * _capacity, i * _capacity + _capacity));
    }
    tubes.add(<int>[]);
    tubes.add(<int>[]);
    return tubes;
  }

  /// Mid-game variant: one tube fully sorted and one partly sorted, with two
  /// empty tubes so a valid pour is always available.
  List<List<int>> _buildAlibiLevel(int level) {
    final rng = math.Random(level * 6151 + 29);
    final colorCount = _colorCountFor(level);

    final pool = <int>[];
    for (var c = 0; c < colorCount; c++) {
      pool.addAll(List<int>.filled(_capacity, c));
    }

    final tubes = <List<int>>[];
    // Tube 0: a finished tube.
    tubes.add(<int>[0, 0, 0, 0]);
    pool.removeRange(0, _capacity);

    // Tube 1: two identical layers at the bottom, then a random topping.
    final bottom = <int>[1, 1];
    var removed = 0;
    pool.removeWhere((value) {
      if (value == 1 && removed < 2) {
        removed++;
        return true;
      }
      return false;
    });
    pool.shuffle(rng);
    final top = <int>[pool.removeLast(), pool.removeLast()];
    tubes.add(<int>[...bottom, ...top]);

    pool.shuffle(rng);
    final mixedTubes = colorCount - 2;
    for (var i = 0; i < mixedTubes; i++) {
      tubes.add(pool.sublist(i * _capacity, i * _capacity + _capacity));
    }
    tubes.add(<int>[]);
    tubes.add(<int>[]);
    return tubes;
  }

  // ---------------------------------------------------------------- gameplay

  void _onTubeTap(int index) {
    if (_tubes.isEmpty) return;

    final selected = _selected;
    if (selected == null) {
      if (_tubes[index].isEmpty) return;
      setState(() => _selected = index);
      return;
    }
    if (selected == index) {
      setState(() => _selected = null);
      return;
    }
    if (_canPour(selected, index)) {
      _history.add(_cloneTubes(_tubes));
      setState(() {
        _pour(selected, index);
        _selected = null;
      });
      if (_isSolved()) _onSolved();
    } else {
      // Switch the selection to the tapped tube when it holds liquid.
      setState(() => _selected = _tubes[index].isEmpty ? null : index);
    }
  }

  bool _canPour(int from, int to) {
    final src = _tubes[from];
    final dst = _tubes[to];
    if (src.isEmpty) return false;
    if (dst.length >= _capacity) return false;
    if (dst.isEmpty) return true;
    return dst.last == src.last;
  }

  void _pour(int from, int to) {
    final src = _tubes[from];
    final dst = _tubes[to];
    final color = src.last;

    var run = 0;
    for (var i = src.length - 1; i >= 0 && src[i] == color; i--) {
      run++;
    }
    final space = _capacity - dst.length;
    final moving = math.min(run, space);
    for (var i = 0; i < moving; i++) {
      dst.add(src.removeLast());
    }
  }

  bool _isSolved() {
    for (final tube in _tubes) {
      if (tube.isEmpty) continue;
      if (tube.length != _capacity) return false;
      for (final value in tube) {
        if (value != tube.first) return false;
      }
    }
    return true;
  }

  List<List<int>> _cloneTubes(List<List<int>> source) =>
      source.map((tube) => List<int>.from(tube)).toList();

  void _undo() {
    if (_history.isEmpty) return;
    setState(() {
      _tubes = _history.removeLast();
      _selected = null;
    });
  }

  Future<void> _loadLevel(int level) async {
    setState(() {
      _level = level;
      _tubes = _buildLevel(level);
      _history.clear();
      _selected = null;
    });
    await AppStorage.saveWaterSortLevel(level);
  }

  Future<void> _onSolved() async {
    final next = _level + 1;
    await AppStorage.saveWaterSortLevel(next);
    if (!mounted) return;

    final goNext = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Level complete!'),
        content: Text('Level $_level sorted. Ready for level $next?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Stay here'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Next level'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (goNext == true) await _loadLevel(next);
  }

  // ------------------------------------------------------------------- ui

  @override
  Widget build(BuildContext context) {
    return guardBoard(
      Scaffold(
        backgroundColor: _pageBg,
        appBar: AppBar(
          backgroundColor: const Color(0xFF161C28),
          foregroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: handleBoardBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: const Text(
            'Water Sort',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: <Widget>[
            IconButton(
              tooltip: 'Restart level',
              onPressed: () => _loadLevel(_level),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              children: <Widget>[
                _buildHeader(),
                const SizedBox(height: 16),
                Expanded(
                  child: Center(
                    child: _tubes.isEmpty
                        ? const CircularProgressIndicator()
                        : _buildTubes(),
                  ),
                ),
                const SizedBox(height: 12),
                _buildControls(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Icon(Icons.water_drop_rounded, color: _tubeSelected, size: 24),
            const SizedBox(width: 8),
            Text(
              'Level $_level',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Tap a tube, then tap another to pour matching colours.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildTubes() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 20,
      children: List<Widget>.generate(_tubes.length, _buildTube),
    );
  }

  Widget _buildTube(int index) {
    final tube = _tubes[index];
    final selected = _selected == index;
    const double layer = (_tubeHeight - 4) / _capacity;

    final layers = <Widget>[];
    for (var i = 0; i < tube.length; i++) {
      layers.add(Positioned(
        left: 0,
        right: 0,
        bottom: i * layer,
        height: layer,
        child: ColoredBox(
          color: _liquidPalette[tube[i] % _liquidPalette.length],
        ),
      ));
    }

    return GestureDetector(
      onTap: () => _onTubeTap(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 56,
        height: _tubeHeight,
        decoration: BoxDecoration(
          color: _tubeBg,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(10),
            bottom: Radius.circular(26),
          ),
          border: Border.all(
            color: selected ? _tubeSelected : _tubeBorder,
            width: selected ? 3 : 2,
          ),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(8),
            bottom: Radius.circular(24),
          ),
          child: Stack(children: layers),
        ),
      ),
    );
  }

  Widget _buildControls() {
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF3A4356)),
            ),
            onPressed: _history.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo_rounded),
            label: const Text('Undo'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF3A4356)),
            ),
            onPressed: () => _loadLevel(_level),
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Restart'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF3D5AFE),
            ),
            onPressed: () => _loadLevel(_level + 1),
            icon: const Icon(Icons.skip_next_rounded),
            label: const Text('Next'),
          ),
        ),
      ],
    );
  }
}
