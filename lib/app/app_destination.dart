import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/board/board_menu.dart';
import 'package:rooklab/features/books/book_reader_screen.dart';
import 'package:rooklab/features/books/book_screen.dart';
import 'package:rooklab/features/books/books_screen.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/player_icon.dart';
import 'package:rooklab/features/games/player_screen.dart';
import 'package:rooklab/features/games/ratings_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/games/who_are_you.dart';
import 'package:rooklab/features/insights/insight_filters.dart';
import 'package:rooklab/features/insights/insight_summary.dart';
import 'package:rooklab/features/insights/insights_screen.dart';
import 'package:rooklab/features/insights/topic_screen.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/openings/played_screen.dart';
import 'package:rooklab/features/openings/repertoire_screen.dart';
import 'package:rooklab/features/openings/repertoires_screen.dart';
import 'package:rooklab/features/openings/train_repertoire_screen.dart';
import 'package:rooklab/features/play/play_options.dart';
import 'package:rooklab/features/play/play_screen.dart';
import 'package:rooklab/features/settings/board_gallery.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/features/settings/marks_introduction.dart';
import 'package:rooklab/features/settings/marks_screen.dart';
import 'package:rooklab/features/settings/settings_part.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/features/training/mistakes_screen.dart';
import 'package:rooklab/features/training/new_set_screen.dart';
import 'package:rooklab/features/training/own_puzzle_list.dart';
import 'package:rooklab/features/training/own_puzzle_screen.dart';
import 'package:rooklab/features/training/own_puzzles_screen.dart';
import 'package:rooklab/features/training/progress_parts.dart';
import 'package:rooklab/features/training/progress_screen.dart';
import 'package:rooklab/features/training/puzzle_screen.dart';
import 'package:rooklab/features/training/puzzle_sets_screen.dart';
import 'package:rooklab/features/training/repeat_openings_screen.dart';
import 'package:rooklab/features/training/set_options_screen.dart';
import 'package:rooklab/features/training/set_words.dart';
import 'package:rooklab/features/training/spaced_options_screen.dart';
import 'package:rooklab/features/training/spaced_set_screen.dart';
import 'package:rooklab/features/training/spaced_train_screen.dart';
import 'package:rooklab/features/training/storm_screen.dart';
import 'package:rooklab/features/training/streak_screen.dart';
import 'package:rooklab/features/training/themes_screen.dart';
import 'package:rooklab/features/training/today_screen.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/features/training/traps_screen.dart';
import 'package:rooklab/features/training/woodpecker_set_screen.dart';
import 'package:rooklab/features/training/woodpecker_train_screen.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/training/puzzles.dart';

/// The places the main navigation leads to, in order. The app starts with the first, and going back leads
/// there. That is the training, because it has something to do for everybody from the first minute on,
/// without games, downloads or the internet, and says every day what is due.
///
/// The board is not among them. It is a tool that the others open: see `boardLocation`.
///
/// Add one when its feature is ready to use, not before.
enum AppDestination {
  training(path: '/training', icon: Icons.school_outlined, selectedIcon: Icons.school),
  play(path: '/play', icon: Icons.play_circle_outline, selectedIcon: Icons.play_circle),
  games(path: '/games', icon: Icons.list_alt, selectedIcon: Icons.list_alt),
  books(path: '/books', icon: Icons.menu_book_outlined, selectedIcon: Icons.menu_book),
  settings(path: '/settings', icon: Icons.settings_outlined, selectedIcon: Icons.settings);

  const AppDestination({required this.path, required this.icon, required this.selectedIcon});

  final String path;
  final IconData icon;
  final IconData selectedIcon;

  String label(AppLocalizations l10n) => switch (this) {
    play => l10n.destinationPlay,
    games => l10n.destinationGames,
    training => l10n.destinationTraining,
    books => l10n.destinationBooks,
    settings => l10n.destinationSettings,
  };

  Widget get screen => switch (this) {
    play => const PlayScreen(),
    games => _games(null),
    training => const TrainingScreen(boardMenu: BoardMenu()),
    books => const BooksScreen(boardMenu: BoardMenu()),
    settings => _settings(null),
  };

  /// What is pointed out on boards. It is below every page that leads there, so that going back leads to
  /// where the user was.
  static GoRoute get marks => GoRoute(
    path: 'marks',
    builder: (_, _) => const MarksScreen(),
    routes: [
      GoRoute(path: MarksScreen.threats, builder: (_, _) => const MarksIntroduction.threats()),
      GoRoute(
        path: MarksScreen.keyElements,
        builder: (_, _) => const MarksIntroduction.keyElements(),
      ),
    ],
  );

  static GoRoute _report([String path = ':id']) => GoRoute(
    path: path,
    builder: (_, state) => ReportScreen(
      state.pathParameters['id']!,
      ply: int.tryParse(state.uri.queryParameters['ply'] ?? ''),
    ),
  );

  /// The players, with the page about [group].
  static GamesScreen _games(GameGroup? group) => GamesScreen(
    group: group,
    boardMenu: const BoardMenu(),
    pageOf: (group, {required hasBack, required isChosen}) => PlayerScreen(
      group,
      hasBack: hasBack,
      isChosen: isChosen,
      insights: ({required count, required onAnalyse}) =>
          InsightSummary(group, path: groupLocation(group), count: count, onAnalyse: onAnalyse),
    ),
  );

  /// A page that leads on from a list. If they are side by side, only one of them changes, so that nothing moves.
  static Page<void> _besideList(BuildContext context, GoRouterState state, Widget child) =>
      WindowSize.of(context) == WindowSize.compact
      ? MaterialPage(key: state.pageKey, child: child)
      : NoTransitionPage(key: state.pageKey, child: child);

  static SettingsScreen _settings(SettingsPart? part) => SettingsScreen(
    part: part,
    playOptions: ({required hasBack}) => PlayOptions(hasBack: hasBack),
  );

  /// The page about a group, below that with the players.
  static GoRoute _pageAbout({
    required String path,
    required GameGroup Function(GoRouterState state) groupOf,
  }) => GoRoute(
    path: path,
    pageBuilder: (context, state) => _besideList(context, state, _games(groupOf(state))),
    routes: _pagesAbout(groupOf),
  );

  /// All games of the user, wherever they were played. They are below every page that leads there, so that going back
  /// leads to where the user was.
  static GoRoute _insightsBelow(AppDestination destination) {
    final path = '${destination.path}/insights';
    return GoRoute(
      path: 'insights',
      builder: (_, _) => InsightsScreen(
        const UserGames(),
        path: path,
        parent: destination.path,
        whoAreYou: const WhoAreYou(),
      ),
      routes: [
        ..._historyOf((_) => const UserGames(), at: (_) => path),
        _topic((_) => const UserGames(), path: ':topic', at: (_) => path, parent: (_) => path),
      ],
    );
  }

  /// The page about a topic at [path], and the games that it leads to.
  static GoRoute _topic(
    GameGroup Function(GoRouterState state) groupOf, {
    required String path,
    required String Function(GameGroup group) at,
    required String Function(GameGroup group) parent,
  }) => GoRoute(
    path: path,
    builder: (_, state) {
      final group = groupOf(state);
      return TopicScreen(
        state.pathParameters['topic']!,
        group: group,
        path: at(group),
        parent: parent(group),
      );
    },
    routes: [_report()],
  );

  /// The pages below the one about a player. What is most important is on that page itself, and leads
  /// to the topics as `about`.
  static List<RouteBase> _pagesAbout(GameGroup Function(GoRouterState state) groupOf) => [
    ..._historyOf(groupOf, at: groupLocation),
    _topic(
      groupOf,
      path: 'about/:topic',
      at: (group) => '${groupLocation(group)}/about',
      parent: groupLocation,
    ),
    GoRoute(
      path: 'insights',
      builder: (_, state) {
        final group = groupOf(state);
        final parent = groupLocation(group);
        return InsightsScreen(group, path: '$parent/insights', parent: parent);
      },
      routes: [
        _topic(
          groupOf,
          path: ':topic',
          at: (group) => '${groupLocation(group)}/insights',
          parent: (group) => '${groupLocation(group)}/insights',
        ),
      ],
    ),
    _report('game/:id'),
  ];

  /// The pages with the openings and the ratings of a group. They are below the one [at] an address.
  static List<RouteBase> _historyOf(
    GameGroup Function(GoRouterState state) groupOf, {
    required String Function(GameGroup group) at,
  }) => [
    GoRoute(
      path: 'plays',
      builder: (_, state) {
        final group = groupOf(state);
        return PlayedScreen(
          group,
          parent: at(group),
          filters: InsightFilters(group, hasSide: false, hasOutcome: false),
        );
      },
    ),
    GoRoute(
      path: 'ratings',
      builder: (_, state) {
        final group = groupOf(state);
        return RatingsScreen(group, parent: at(group));
      },
    ),
  ];

  static GameGroup _personIn(GoRouterState state) => GamesOfPerson(state.pathParameters['person']!);

  /// The player that an address is about. An unknown site leads to the games of nobody.
  static GameGroup _playerIn(GoRouterState state) =>
      switch (GameSite.values.asNameMap()[state.pathParameters['site']]) {
        final site? => GamesOfPlayer(site, state.pathParameters['name']!),
        null => const OtherGames(),
      };

  static PuzzleLane _laneIn(GoRouterState state) =>
      PuzzleLane.of(state.uri.queryParameters['show']) ?? PuzzleLane.training;

  /// The puzzles from the games of somebody.
  static GoRoute _ownPuzzles(String path, GameGroup Function(GoRouterState state) groupOf) =>
      GoRoute(
        path: path,
        builder: (_, state) => OwnPuzzleList(groupOf(state), lane: _laneIn(state)),
        routes: [
          GoRoute(
            path: 'puzzle',
            builder: (_, state) => OwnPuzzleScreen(
              groupOf(state),
              // Another address is another puzzle, even while one is open.
              key: ValueKey(state.uri),
              id: state.uri.queryParameters['id'] ?? '',
              lane: _laneIn(state),
            ),
          ),
        ],
      );

  /// All sets of puzzles. It is the same page below the sets of either kind, so going back from one of them looks like
  /// going back.
  static Page<void> _allSets(BuildContext _, GoRouterState _) =>
      const MaterialPage(key: ValueKey(setsLocation), child: PuzzleSetsScreen());

  /// Each kind had a page of its own once. The addresses of the sets still begin with it.
  static String? _toAllSets(BuildContext _, GoRouterState state) =>
      state.uri.path == state.matchedLocation ? setsLocation : null;

  /// The pages that the [screen] leads to.
  List<RouteBase> get pages => switch (this) {
    games => [
      _pageAbout(path: 'players/:site/:name', groupOf: _playerIn),
      _pageAbout(path: 'people/:person', groupOf: _personIn),
      _pageAbout(path: 'other', groupOf: (_) => const OtherGames()),
      _insightsBelow(games),
      _report(),
    ],
    training => [
      GoRoute(path: 'puzzles', builder: (_, _) => const PuzzleScreen()),
      GoRoute(path: 'streak', builder: (_, _) => const StreakScreen()),
      GoRoute(path: 'storm', builder: (_, _) => const StormScreen()),
      GoRoute(
        path: 'sets',
        pageBuilder: _allSets,
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, state) => NewSetScreen(
              // Another address is another choice, even while the page is open.
              key: ValueKey(state.uri),
              method:
                  SetMethod.values.asNameMap()[state.uri.queryParameters['method']] ??
                  SetMethod.spaced,
            ),
          ),
        ],
      ),
      GoRoute(
        path: 'woodpecker',
        redirect: _toAllSets,
        pageBuilder: _allSets,
        routes: [
          GoRoute(path: 'new', redirect: (_, _) => newSetLocation(SetMethod.woodpecker)),
          GoRoute(
            path: ':id',
            builder: (_, state) => WoodpeckerSetScreen(state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'options',
                builder: (_, state) => SetOptionsScreen(state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'train',
                builder: (_, state) => WoodpeckerTrainScreen(state.pathParameters['id']!),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: 'spaced',
        redirect: _toAllSets,
        pageBuilder: _allSets,
        routes: [
          GoRoute(path: 'new', redirect: (_, _) => newSetLocation(SetMethod.spaced)),
          GoRoute(
            path: ':id',
            builder: (_, state) => SpacedSetScreen(state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'options',
                builder: (_, state) => SpacedOptionsScreen(state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'train',
                builder: (_, state) => SpacedTrainScreen(state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'more',
                builder: (_, state) =>
                    SpacedTrainScreen(state.pathParameters['id']!, wantsMore: true),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: 'own',
        builder: (_, _) => OwnPuzzlesScreen(
          iconOf: (player) => PlayerIcon(site: player.site, name: player.name),
          whoAreYou: const WhoAreYou(),
        ),
        routes: [
          _ownPuzzles('other', (_) => const OtherGames()),
          _ownPuzzles('players/:site/:name', _playerIn),
        ],
      ),
      GoRoute(path: 'today', builder: (_, _) => const TodayScreen()),
      GoRoute(
        path: 'mistakes',
        builder: (_, _) => const MistakesScreen(whoAreYou: WhoAreYou()),
      ),
      GoRoute(
        path: 'openings',
        builder: (_, _) => const OpeningsScreen(),
        routes: [GoRoute(path: 'repeat', builder: (_, _) => const RepeatOpeningsScreen())],
      ),
      GoRoute(
        path: 'repertoire',
        builder: (_, _) => const RepertoiresScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => RepertoireScreen(state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'train',
                builder: (_, state) => TrainRepertoireScreen(state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'lines',
                builder: (_, state) =>
                    TrainRepertoireScreen(state.pathParameters['id']!, isWhole: true),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: 'traps',
        builder: (_, _) => const TrapsScreen(),
        routes: [
          GoRoute(path: ':name', builder: (_, state) => TrapScreen(state.pathParameters['name']!)),
        ],
      ),
      GoRoute(
        path: 'progress',
        builder: (_, _) => const ProgressScreen(),
        routes: [
          GoRoute(path: 'themes', builder: (_, _) => const ThemesScreen()),
          // The same page as from the training, so that going back leads here.
          GoRoute(
            path: 'puzzles',
            builder: (_, state) => PuzzleScreen(
              // Another theme is another page, even while one is open.
              key: ValueKey(state.uri),
              theme: PuzzleTheme.values.asNameMap()[state.uri.queryParameters['theme']],
              parent: progressLocation,
            ),
          ),
        ],
      ),
      _insightsBelow(training),
    ],
    books => [
      GoRoute(
        path: ':id',
        builder: (_, state) => BookScreen(state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: ':number',
            builder: (_, state) => BookReaderScreen((
              book: state.pathParameters['id']!,
              number: int.tryParse(state.pathParameters['number']!) ?? 0,
            )),
          ),
        ],
      ),
    ],
    settings => [
      for (final part in SettingsPart.values)
        GoRoute(
          path: part.name,
          pageBuilder: (context, state) => _besideList(context, state, _settings(part)),
          routes: switch (part) {
            SettingsPart.board => [
              GoRoute(
                path: 'designs',
                builder: (_, state) =>
                    BoardGallery(showsPieces: state.uri.queryParameters['show'] == 'pieces'),
              ),
              marks,
            ],
            // The same page as below Play, so that going back leads to the settings.
            SettingsPart.play => [marks],
            SettingsPart.engine => [
              GoRoute(path: 'advanced', builder: (_, _) => const EngineOptions()),
            ],
            _ => const [],
          },
        ),
    ],
    play => [
      GoRoute(path: 'options', builder: (_, _) => const PlayOptions(), routes: [marks]),
    ],
  };
}
