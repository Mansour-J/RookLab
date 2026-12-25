import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/board/editor_screen.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/player_screen.dart';
import 'package:rooklab/features/games/players_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/insights/insights_screen.dart';
import 'package:rooklab/features/insights/topic_screen.dart';
import 'package:rooklab/features/play/play_screen.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/features/training/mistakes_screen.dart';
import 'package:rooklab/features/training/openings_screen.dart';
import 'package:rooklab/features/training/progress_screen.dart';
import 'package:rooklab/features/training/puzzle_screen.dart';
import 'package:rooklab/features/training/repeat_openings_screen.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/features/training/traps_screen.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/online/online_game.dart';

/// The places the main navigation leads to, in order.
///
/// Add one when its feature is ready to use, not before.
enum AppDestination {
  board(path: '/board', icon: Icons.grid_on_outlined, selectedIcon: Icons.grid_on),
  play(path: '/play', icon: Icons.play_circle_outline, selectedIcon: Icons.play_circle),
  games(path: '/games', icon: Icons.query_stats_outlined, selectedIcon: Icons.query_stats),
  training(path: '/training', icon: Icons.school_outlined, selectedIcon: Icons.school),
  settings(path: '/settings', icon: Icons.settings_outlined, selectedIcon: Icons.settings);

  const AppDestination({required this.path, required this.icon, required this.selectedIcon});

  final String path;
  final IconData icon;
  final IconData selectedIcon;

  String label(AppLocalizations l10n) => switch (this) {
    board => l10n.destinationBoard,
    play => l10n.destinationPlay,
    games => l10n.destinationGames,
    training => l10n.destinationTraining,
    settings => l10n.destinationSettings,
  };

  Widget get screen => switch (this) {
    board => const BoardScreen(),
    play => const PlayScreen(),
    games => const GamesScreen(),
    training => const TrainingScreen(),
    settings => const SettingsScreen(),
  };

  static final _report = GoRoute(
    path: ':id',
    builder: (_, state) => ReportScreen(
      state.pathParameters['id']!,
      ply: int.tryParse(state.uri.queryParameters['ply'] ?? ''),
    ),
  );

  /// The pages that the [screen] leads to.
  List<RouteBase> get pages => switch (this) {
    board => [GoRoute(path: 'editor', builder: (_, _) => const EditorScreen())],
    games => [
      GoRoute(
        path: 'players',
        builder: (_, _) => const PlayersScreen(),
        routes: [
          GoRoute(
            path: ':site/:name',
            builder: (_, state) =>
                switch (GameSite.values.asNameMap()[state.pathParameters['site']]) {
                  final site? => PlayerScreen((site: site, name: state.pathParameters['name']!)),
                  null => const PlayersScreen(),
                },
          ),
        ],
      ),
      GoRoute(
        path: 'insights',
        builder: (_, _) => const InsightsScreen(),
        routes: [
          GoRoute(
            path: ':topic',
            builder: (_, state) => TopicScreen(state.pathParameters['topic']!),
            routes: [_report],
          ),
        ],
      ),
      _report,
    ],
    training => [
      GoRoute(path: 'puzzles', builder: (_, _) => const PuzzleScreen()),
      GoRoute(path: 'mistakes', builder: (_, _) => const MistakesScreen()),
      GoRoute(
        path: 'openings',
        builder: (_, _) => const OpeningsScreen(),
        routes: [GoRoute(path: 'repeat', builder: (_, _) => const RepeatOpeningsScreen())],
      ),
      GoRoute(
        path: 'traps',
        builder: (_, _) => const TrapsScreen(),
        routes: [
          GoRoute(path: ':name', builder: (_, state) => TrapScreen(state.pathParameters['name']!)),
        ],
      ),
      GoRoute(path: 'progress', builder: (_, _) => const ProgressScreen()),
    ],
    _ => const [],
  };
}
