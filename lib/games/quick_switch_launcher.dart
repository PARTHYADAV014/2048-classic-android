import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game_board_screen.dart';
import '../storage/portal_prefs.dart';
import 'block_blast_screen.dart';
import 'minesweeper_screen.dart';
import 'water_sort_screen.dart';

/// Friendly labels for each quick-switch choice, used by the settings selector.
const Map<String, String> quickSwitchGameLabels = <String, String>{
  PortalPrefs.gameClassic: '2048 Classic',
  PortalPrefs.gameBlockBlast: 'Block Blast',
  PortalPrefs.gameWaterSort: 'Water Sort',
  PortalPrefs.gameMinesweeper: 'Minesweeper',
  PortalPrefs.gameRandom: 'Random (any of the four)',
};

/// The four games a "random" choice can pick from.
const List<String> _pickableGames = <String>[
  PortalPrefs.gameClassic,
  PortalPrefs.gameBlockBlast,
  PortalPrefs.gameWaterSort,
  PortalPrefs.gameMinesweeper,
];

/// Builds the destination game screen for an instant quick-switch exit.
///
/// [key] is one of [PortalPrefs.quickSwitchGameOptions]. `'random'` resolves to
/// one of the four games. Every branch returns the game already in mid-game
/// (alibi) mode, so the switch looks like a game in progress.
Widget buildQuickSwitchScreen(String key) {
  switch (key) {
    case PortalPrefs.gameBlockBlast:
      return const BlockBlastScreen(isAlibiMode: true);
    case PortalPrefs.gameWaterSort:
      return const WaterSortScreen(isAlibiMode: true);
    case PortalPrefs.gameMinesweeper:
      return const MinesweeperScreen(isAlibiMode: true);
    case PortalPrefs.gameRandom:
      return buildQuickSwitchScreen(
        _pickableGames[math.Random().nextInt(_pickableGames.length)],
      );
    case PortalPrefs.gameClassic:
    default:
      return const GameBoardScreen(isAlibiMode: true);
  }
}
