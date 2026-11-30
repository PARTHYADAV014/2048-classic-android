import 'package:flutter/material.dart';

/// Visual palette used to paint the 2048 board.
///
/// Every theme defines the page background, the board surface, the empty-cell
/// color and a color for each tile value. Higher values fall back to the
/// `fallback` entry registered under the key `-1`.
class BoardTheme {
  const BoardTheme({
    required this.name,
    required this.pageBackground,
    required this.boardBackground,
    required this.emptyCell,
    required this.accent,
    required this.onSurface,
    required this.tileColors,
    required this.darkTextValues,
    this.glow = false,
    this.isDark = false,
  });

  final String name;
  final Color pageBackground;
  final Color boardBackground;
  final Color emptyCell;
  final Color accent;
  final Color onSurface;
  final Map<int, Color> tileColors;

  /// Tile values whose label should be drawn in a dark tone instead of white.
  final List<int> darkTextValues;
  final bool glow;
  final bool isDark;

  Color tileColor(int value) => tileColors[value] ?? tileColors[-1]!;

  Color tileTextColor(int value) =>
      darkTextValues.contains(value) ? const Color(0xFF4B4237) : Colors.white;
}

const BoardTheme classicTheme = BoardTheme(
  name: 'Classic',
  pageBackground: Color(0xFFFAF8EF),
  boardBackground: Color(0xFFBBADA0),
  emptyCell: Color(0xFFCDC1B4),
  accent: Color(0xFF8F7A66),
  onSurface: Color(0xFF776E65),
  tileColors: <int, Color>{
    2: Color(0xFFEEE4DA),
    4: Color(0xFFEDE0C8),
    8: Color(0xFFF2B179),
    16: Color(0xFFF59563),
    32: Color(0xFFF67C5F),
    64: Color(0xFFF65E3B),
    128: Color(0xFFEDCF72),
    256: Color(0xFFEDCC61),
    512: Color(0xFFEDC850),
    1024: Color(0xFFEDC53F),
    2048: Color(0xFFEDC22E),
    4096: Color(0xFF3C3A32),
    8192: Color(0xFF2E2B25),
    -1: Color(0xFF3C3A32),
  },
  darkTextValues: <int>[2, 4],
);

const BoardTheme neonTheme = BoardTheme(
  name: 'Neon Dark',
  pageBackground: Color(0xFF080A0F),
  boardBackground: Color(0xFF0E1117),
  emptyCell: Color(0xFF1B2230),
  accent: Color(0xFF3BE8FF),
  onSurface: Color(0xFF9FB3D1),
  tileColors: <int, Color>{
    2: Color(0xFF20304F),
    4: Color(0xFF25406B),
    8: Color(0xFF1F6FEB),
    16: Color(0xFF00A6E0),
    32: Color(0xFF00D1C1),
    64: Color(0xFF00E676),
    128: Color(0xFF7CE04B),
    256: Color(0xFFE8D100),
    512: Color(0xFFFF9800),
    1024: Color(0xFFFF4D8D),
    2048: Color(0xFFB14CFF),
    4096: Color(0xFF7C4DFF),
    8192: Color(0xFF00E5FF),
    -1: Color(0xFFB14CFF),
  },
  darkTextValues: <int>[],
  glow: true,
  isDark: true,
);

const BoardTheme oceanTheme = BoardTheme(
  name: 'Ocean',
  pageBackground: Color(0xFF06283D),
  boardBackground: Color(0xFF0B3954),
  emptyCell: Color(0xFF135174),
  accent: Color(0xFF35C4E8),
  onSurface: Color(0xFFBFE6F5),
  tileColors: <int, Color>{
    2: Color(0xFFD8F3FA),
    4: Color(0xFFB4E6F5),
    8: Color(0xFF8AD6EF),
    16: Color(0xFF5CC0E5),
    32: Color(0xFF2FA6D6),
    64: Color(0xFF1E86BE),
    128: Color(0xFF1B6FA8),
    256: Color(0xFF155C8F),
    512: Color(0xFF0F4A76),
    1024: Color(0xFF0A3A5E),
    2048: Color(0xFF062A46),
    4096: Color(0xFF041E33),
    -1: Color(0xFF041E33),
  },
  darkTextValues: <int>[2, 4, 8, 16],
  isDark: true,
);

const BoardTheme sunsetTheme = BoardTheme(
  name: 'Sunset',
  pageBackground: Color(0xFF2E1226),
  boardBackground: Color(0xFF4A1E3C),
  emptyCell: Color(0xFF62294E),
  accent: Color(0xFFFF7A59),
  onSurface: Color(0xFFF6D5E4),
  tileColors: <int, Color>{
    2: Color(0xFFFFE3B3),
    4: Color(0xFFFFC97A),
    8: Color(0xFFFFAE47),
    16: Color(0xFFFF8C29),
    32: Color(0xFFF65E1F),
    64: Color(0xFFE23E2C),
    128: Color(0xFFC72952),
    256: Color(0xFFA51E63),
    512: Color(0xFF7E1A6B),
    1024: Color(0xFF5C1364),
    2048: Color(0xFF3D0C4E),
    4096: Color(0xFF2A0738),
    -1: Color(0xFF2A0738),
  },
  darkTextValues: <int>[2, 4],
  isDark: true,
);

const List<BoardTheme> boardThemes = <BoardTheme>[
  classicTheme,
  neonTheme,
  oceanTheme,
  sunsetTheme,
];

/// Currently selected board theme, shared by the home screen and the game.
final ValueNotifier<BoardTheme> currentBoardTheme =
    ValueNotifier<BoardTheme>(classicTheme);

BoardTheme boardThemeByName(String? name) {
  for (final theme in boardThemes) {
    if (theme.name == name) return theme;
  }
  return classicTheme;
}
