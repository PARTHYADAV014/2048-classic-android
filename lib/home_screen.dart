import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'app_storage.dart';
import 'board_theme.dart';
import 'game_board_screen.dart';
import 'portal_view.dart';
import 'tips_viewer_screen.dart';

/// Home screen: search field, best score, theme picker, play and share.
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
    // Re-read the pin whenever the screen comes back to the front, so a pin
    // change applies immediately without restarting the app.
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
    final savedGame = await AppStorage.hasSavedGame();
    final themeName = await AppStorage.readThemeName();
    if (!mounted) return;

    currentBoardTheme.value = boardThemeByName(themeName);
    setState(() {
      _accessPin = pin;
      _best = best;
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
        boardThemes.where((t) => _matches(t.name)).toList(growable: false);
    final showTips = _matches('game tips rules help');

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
            _buildThemeSection(visibleThemes),
            const SizedBox(height: 18),
            _buildPlayButton(),
            const SizedBox(height: 12),
            _buildShareButton(),
            if (showTips) ...<Widget>[
              const SizedBox(height: 18),
              _buildTipsEntry(),
            ],
            if (visibleThemes.isEmpty && !showTips) _buildNoResults(),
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
        hintText: 'Search themes & tips',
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
          '2048 Classic',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w900,
            color: _theme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Swipe, merge and chase the highest tile.',
          style: TextStyle(
            fontSize: 14,
            color: _theme.onSurface.withValues(alpha: 0.8),
          ),
        ),
      ],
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

  Widget _buildThemeSection(List<BoardTheme> visibleThemes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Board theme',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _theme.onSurface,
          ),
        ),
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

  Widget _buildPlayButton() {
    return SizedBox(
      height: 58,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: _theme.accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: () => _openGame(quickSwitch: false),
        icon: Icon(_hasSavedGame ? Icons.play_arrow_rounded : Icons.sports_esports_rounded),
        label: Text(
          _hasSavedGame ? 'Resume game' : 'Play 2048',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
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
