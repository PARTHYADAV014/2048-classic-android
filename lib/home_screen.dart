import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'app_storage.dart';
import 'board_theme.dart';
import 'game_board_screen.dart';
import 'games/block_blast_screen.dart';
import 'games/minesweeper_screen.dart';
import 'games/water_sort_screen.dart';
import 'portal_view.dart';
import 'tips_viewer_screen.dart';

/// Home screen: access search field, arcade grid, theme picker and share.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();

  String _accessPin = AppStorage.defaultAccessPin;
  String _query = '';
  int _best = 0;
  int _blockBlastBest = 0;
  int _waterSortLevel = 1;
  int _minesweeperBest = 0;
  bool _hasSavedGame = false;
  BoardTheme _theme = currentBoardTheme.value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    currentBoardTheme.addListener(_onThemeChanged);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    currentBoardTheme.removeListener(_onThemeChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-read the pin and stats whenever the screen comes back to the front, so
    // a pin change or a finished game applies immediately.
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  void _onThemeChanged() {
    if (mounted) setState(() => _theme = currentBoardTheme.value);
  }

  Future<void> _refresh() async {
    final pin = await AppStorage.readAccessPin();
    final best = await AppStorage.readBestScore();
    final blockBest = await AppStorage.readBlockBlastBest();
    final waterLevel = await AppStorage.readWaterSortLevel();
    final mineBest = await AppStorage.readMinesweeperBest();
    final savedGame = await AppStorage.hasSavedGame();
    final themeName = await AppStorage.readThemeName();
    if (!mounted) return;

    currentBoardTheme.value = boardThemeByName(themeName);
    setState(() {
      _accessPin = pin;
      _best = best;
      _blockBlastBest = blockBest;
      _waterSortLevel = waterLevel;
      _minesweeperBest = mineBest;
      _hasSavedGame = savedGame;
      _theme = currentBoardTheme.value;
    });
  }

  // -------------------------------------------------------------- searching

  void _onSearchChanged(String raw) {
    // Access request: the moment the field contains the stored pin, wipe the
    // field, drop the keyboard and open the portal without any feedback.
    if (_accessPin.isNotEmpty && raw == _accessPin) {
      _searchController.clear();
      FocusScope.of(context).unfocus();
      setState(() => _query = '');
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const PortalView()),
      );
      return;
    }

    setState(() => _query = raw.trim().toLowerCase());
  }

  bool _matches(String text) =>
      _query.isEmpty || text.toLowerCase().contains(_query);

  // ---------------------------------------------------------------- actions

  void _openGame({required bool quickSwitch}) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => GameBoardScreen(isAlibiMode: quickSwitch),
          ),
        )
        .then((_) => _refresh());
  }

  Future<void> _openBlockBlast() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const BlockBlastScreen()),
    );
    if (mounted) await _refresh();
  }

  Future<void> _openWaterSort() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const WaterSortScreen()),
    );
    if (mounted) await _refresh();
  }

  Future<void> _openMinesweeper() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const MinesweeperScreen()),
    );
    if (mounted) await _refresh();
  }

  /// Formats a best time in seconds as MM:SS, or a dash when unset.
  String _bestTimeLabel(int seconds) {
    if (seconds <= 0) return '--:--';
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(
        text: 'I reached $_best points in 2048 Classic. Can you beat it?',
      ),
    );
  }

  void _selectTheme(BoardTheme theme) {
    currentBoardTheme.value = theme;
    AppStorage.writeThemeName(theme.name);
    setState(() => _theme = theme);
  }

  // ------------------------------------------------------------------- ui

  @override
  Widget build(BuildContext context) {
    final visibleThemes =
        boardThemes.where((theme) => _matches(theme.name)).toList(growable: false);
    final showTips = _matches('game tips rules help');
    final cards = _buildCards();

    return Scaffold(
      backgroundColor: _theme.pageBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: <Widget>[
            _buildSearchField(),
            const SizedBox(height: 18),
            _buildHeader(),
            const SizedBox(height: 18),
            _buildBestScoreCard(),
            const SizedBox(height: 18),
            _buildSectionTitle('Arcade games'),
            const SizedBox(height: 10),
            if (cards.isEmpty) _buildNoResults() else _buildGrid(cards),
            const SizedBox(height: 18),
            _buildThemeSection(visibleThemes),
            const SizedBox(height: 18),
            _buildShareButton(),
            if (showTips) ...<Widget>[
              const SizedBox(height: 18),
              _buildTipsEntry(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      textInputAction: TextInputAction.search,
      // The keyboard must never learn or suggest the access pin.
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      decoration: InputDecoration(
        hintText: 'Search games, themes & tips',
        prefixIcon: const Icon(Icons.search_rounded),
        filled: true,
        fillColor: _theme.isDark
            ? _theme.boardBackground
            : Colors.white.withValues(alpha: 0.85),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Arcade Hub',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w900,
            color: _theme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Four offline games. Tap a card to play.',
          style: TextStyle(
            fontSize: 14,
            color: _theme.onSurface.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: _theme.onSurface,
      ),
    );
  }

  Widget _buildBestScoreCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
      decoration: BoxDecoration(
        color: _theme.accent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 34),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'BEST SCORE',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              Text(
                '$_best',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildCards() {
    final cards = <Widget>[];

    if (_matches('2048 classic numbers merge swipe tiles')) {
      cards.add(_gameCard(
        title: '2048 Classic',
        subtitle:
            _hasSavedGame ? 'Resume your saved board' : 'Swipe and merge tiles',
        icon: Icons.grid_4x4_rounded,
        gradient: const <Color>[Color(0xFFF2B179), Color(0xFFF65E3B)],
        statLabel: 'Best',
        statValue: '$_best',
        onTap: () => _openGame(quickSwitch: false),
      ));
    }

    if (_matches('block blast blocks puzzle grid combo')) {
      cards.add(_gameCard(
        title: 'Block Blast',
        subtitle: 'Drop blocks and clear lines',
        icon: Icons.apps_rounded,
        gradient: const <Color>[Color(0xFF4FC3F7), Color(0xFF3D5AFE)],
        statLabel: 'Best',
        statValue: '$_blockBlastBest',
        onTap: _openBlockBlast,
      ));
    }

    if (_matches('water sort colour colors tube liquid pour puzzle')) {
      cards.add(_gameCard(
        title: 'Water Sort',
        subtitle: 'Pour and sort the colours',
        icon: Icons.water_drop_rounded,
        gradient: const <Color>[Color(0xFF9575CD), Color(0xFF00ACC1)],
        statLabel: 'Level',
        statValue: '$_waterSortLevel',
        onTap: _openWaterSort,
      ));
    }

    if (_matches('mine minesweeper flags field grid bombsweeper')) {
      cards.add(_gameCard(
        title: 'Minesweeper',
        subtitle: 'Clear the field, avoid the mines',
        icon: Icons.flag_rounded,
        gradient: const <Color>[Color(0xFF26C6DA), Color(0xFF3949AB)],
        statLabel: 'Best',
        statValue: _bestTimeLabel(_minesweeperBest),
        onTap: _openMinesweeper,
      ));
    }

    return cards;
  }

  Widget _buildGrid(List<Widget> cards) {
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 14,
      mainAxisSpacing: 14,
      childAspectRatio: 0.82,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: cards,
    );
  }

  Widget _gameCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradient,
    required String statLabel,
    required String statValue,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: Colors.white, size: 26),
                ),
                const Spacer(),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$statLabel: $statValue',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThemeSection(List<BoardTheme> visibleThemes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildSectionTitle('Board theme'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: visibleThemes.map((theme) {
            final selected = theme.name == _theme.name;
            return ChoiceChip(
              label: Text(theme.name),
              selected: selected,
              onSelected: (_) => _selectTheme(theme),
              selectedColor: theme.accent,
              labelStyle: TextStyle(
                color: selected ? Colors.white : _theme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildShareButton() {
    return SizedBox(
      height: 50,
      child: OutlinedButton.icon(
        onPressed: _share,
        icon: const Icon(Icons.share_rounded),
        label: const Text('Share my score'),
      ),
    );
  }

  Widget _buildTipsEntry() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.menu_book_rounded, color: Color(0xFF8F7A66)),
        title: const Text('Game tips', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: const Text('Offline rules page for 2048.'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const TipsViewerScreen()),
        ),
      ),
    );
  }

  Widget _buildNoResults() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          'No results for "$_query"',
          style: TextStyle(color: _theme.onSurface.withValues(alpha: 0.7)),
        ),
      ),
    );
  }
}
