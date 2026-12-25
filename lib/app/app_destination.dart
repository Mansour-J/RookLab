import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The places the main navigation leads to, in order.
///
/// Add one when its feature is ready to use, not before.
enum AppDestination {
  board(path: '/board', icon: Icons.grid_on_outlined, selectedIcon: Icons.grid_on),
  settings(path: '/settings', icon: Icons.settings_outlined, selectedIcon: Icons.settings);

  const AppDestination({required this.path, required this.icon, required this.selectedIcon});

  final String path;
  final IconData icon;
  final IconData selectedIcon;

  String label(AppLocalizations l10n) => switch (this) {
    board => l10n.destinationBoard,
    settings => l10n.destinationSettings,
  };

  Widget get screen => switch (this) {
    board => const BoardScreen(),
    settings => const SettingsScreen(),
  };
}
