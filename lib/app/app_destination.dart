import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/board/board_header.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/board/board_menu.dart';
import 'package:rooklab/features/board/board_panel.dart';
import 'package:rooklab/features/books/book_reader_screen.dart';
import 'package:rooklab/features/books/book_screen.dart';
import 'package:rooklab/features/books/books_screen.dart';
import 'package:rooklab/features/books/diagrams_screen.dart';
import 'package:rooklab/features/books/document_screen.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/own_games_screen.dart';
import 'package:rooklab/features/games/player_icon.dart';
import 'package:rooklab/features/games/player_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/games/who_are_you.dart';
import 'package:rooklab/features/insights/insights_tab.dart';
import 'package:rooklab/features/insights/main_finding.dart';
import 'package:rooklab/features/insights/topic_screen.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/openings/played_tab.dart';
import 'package:rooklab/features/openings/repertoire_screen.dart';
import 'package:rooklab/features/openings/repertoires_screen.dart';
import 'package:rooklab/features/openings/train_repertoire_screen.dart';
import 'package:rooklab/features/play/play_options.dart';
import 'package:rooklab/features/play/play_screen.dart';
import 'package:rooklab/features/scan/scan_screen.dart';
import 'package:rooklab/features/settings/board_gallery.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/features/settings/marks_introduction.dart';
import 'package:rooklab/features/settings/marks_screen.dart';
import 'package:rooklab/features/settings/settings_part.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/features/studies/studies_screen.dart';
import 'package:rooklab/features/studies/study_screen.dart';
import 'package:rooklab/features/studies/train_studies_screen.dart';
import 'package:rooklab/features/training/mistakes_card.dart';
import 'package:rooklab/features/training/new_set_screen.dart';
import 'package:rooklab/features/training/own_games_progress.dart';
import 'package:rooklab/features/training/own_games_words.dart';
import 'package:rooklab/features/training/own_puzzle_list.dart';
import 'package:rooklab/features/training/own_puzzle_screen.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart' show ownPuzzlesLocation;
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
import 'package:rooklab/training/due.dart';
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
    training => l10n.destinationToday,
    books => l10n.destinationBooks,
    settings => l10n.destinationSettings,
  };

  Widget get screen => switch (this) {
    play => const PlayScreen(),
    games => _games(null, PlayerTab.games),
    training => TrainingScreen(
      boardMenu: const BoardMenu(),
      openBoard: (context) => context.go(boardLocation),
    ),
    books => const BooksScreen(boardMenu: BoardMenu()),
    settings => _settings(null),
  };

  static Widget _boardBeside({required Widget top, required VoidCallback onClose}) => BoardPanel(
    header: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        top,
        BoardHeader(onBack: onClose, isBeside: true),
      ],
    ),
  );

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
  static GamesScreen _games(GameGroup? group, PlayerTab tab) => GamesScreen(
    group: group,
    boardMenu: const BoardMenu(),
    pageOf: (group, {required hasBack, required isChosen}) => _player(
      group,
      tab,
      location: groupLocation(group),
      parent: hasBack ? games.path : null,
      isChosen: isChosen,
    ),
  );

  /// The page about [group] at [location], with what other features have to say about it.
  static PlayerScreen _player(
    GameGroup group,
    PlayerTab tab, {
    required String location,
    required String? parent,
    required bool isChosen,
  }) => PlayerScreen(
    group,
    tab: tab,
    location: location,
    parent: parent,
    isChosen: isChosen,
    insights: ({required path, required filterButton, required filterChips, required analyse}) =>
        InsightsTab(
          group,
          path: path,
          filterButton: filterButton,
          filterChips: filterChips,
          analyse: analyse,
        ),
    openings: ({required filter}) => PlayedTab(group, filter: filter),
  );

  /// A page that leads on from a list. If they are side by side, only one of them changes, so that nothing moves.
  static Page<void> _besideList(BuildContext context, LocalKey key, Widget child) =>
      WindowSize.of(context) == WindowSize.compact
      ? MaterialPage(key: key, child: child)
      : NoTransitionPage(key: key, child: child);

  static SettingsScreen _settings(SettingsPart? part) => SettingsScreen(
    part: part,
    playOptions: ({required hasBack}) => PlayOptions(hasBack: hasBack),
  );

  /// The page about a group, below that with the players. An earlier version had the topics at `about`.
  static List<GoRoute> _pageAbout({
    required String path,
    required GameGroup Function(GoRouterState state) groupOf,
  }) => [
    ..._tabsOf(
      path: path,
      groupOf: groupOf,
      locationOf: groupLocation,
      pageOf: (context, key, group, tab) => _besideList(context, key, _games(group, tab)),
    ),
    for (final topic in const [':topic', ':topic/:id'])
      GoRoute(
        path: '$path/about/$topic',
        redirect: (_, state) {
          final location = groupLocation(groupOf(state));
          return '${state.uri}'.replaceFirst('$location/about/', '$location/insights/');
        },
      ),
  ];

  /// All games of the user, wherever they were played. They are below every page that leads there, so that going back
  /// leads to where the user was. That page is at [parent].
  static List<GoRoute> _insightsBelow(String parent) {
    final location = '$parent/insights';
    return _tabsOf(
      path: 'insights',
      isOfUser: true,
      groupOf: (_) => const UserGames(),
      locationOf: (_) => location,
      pageOf: (_, key, group, tab) => MaterialPage(
        key: key,
        child: _player(
          group,
          tab,
          location: location,
          parent: parent,
          // The page before this one has asked the sites already, or was no reason to.
          isChosen: false,
        ),
      ),
    );
  }

  /// The tabs of a player. They are next to each other, and not below the first, so that going back leaves the player.
  /// All of them are the same page, which stays as it is while the user goes from one to another.
  static List<GoRoute> _tabsOf({
    required String path,
    bool isOfUser = false,
    required GameGroup Function(GoRouterState state) groupOf,
    required String Function(GameGroup group) locationOf,
    required Page<void> Function(BuildContext context, LocalKey key, GameGroup group, PlayerTab tab)
    pageOf,
  }) {
    return [
      // The names of the topics are below the insights, which would take those of the others for one.
      for (final tab in [
        ...PlayerTab.values.where((it) => it != PlayerTab.insights),
        PlayerTab.insights,
      ])
        GoRoute(
          path: '$path${tab.pathFor(isOfUser ? const UserGames() : const OtherGames())}',
          pageBuilder: (context, state) {
            final group = groupOf(state);
            return pageOf(context, ValueKey(locationOf(group)), group, tab);
          },
          routes: switch (tab) {
            PlayerTab.games => [_report('game/:id')],
            PlayerTab.insights => [
              GoRoute(
                path: ':topic',
                builder: (_, state) {
                  final group = groupOf(state);
                  final location = '${locationOf(group)}${tab.pathFor(group)}';
                  return TopicScreen(
                    state.pathParameters['topic']!,
                    group: group,
                    path: location,
                    parent: location,
                  );
                },
                routes: [_report()],
              ),
            ],
            PlayerTab.openings || PlayerTab.ratings => const [],
          },
        ),
    ];
  }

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
      ..._pageAbout(path: 'players/:site/:name', groupOf: _playerIn),
      ..._pageAbout(path: 'people/:person', groupOf: _personIn),
      ..._pageAbout(path: 'other', groupOf: (_) => const OtherGames()),
      ..._insightsBelow(games.path),
      _report(),
    ],
    training => [
      GoRoute(path: 'scan', builder: (_, _) => const ScanScreen()),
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
        path: 'today',
        builder: (_, _) => const TodayScreen(part: DuePart.withoutMistakes),
      ),
      GoRoute(
        path: 'games',
        builder: (_, _) => OwnGamesScreen(
          location: ownGamesLocation,
          puzzlesLocation: ownPuzzlesLocation,
          mistakes: ({required shape, required boardSize, required analyse}) =>
              MistakesCard(shape: shape, boardSize: boardSize, analyse: analyse),
          finding: const MainFinding(
            UserGames(),
            path: '$ownGamesLocation/finding',
            isAboutAll: true,
          ),
          accuracy: const GamesAccuracy(),
        ),
        routes: [
          GoRoute(
            path: 'mistakes',
            builder: (_, _) => const TodayScreen(part: DuePart.mistakes, parent: ownGamesLocation),
          ),
          _report('game/:id'),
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
          ..._insightsBelow(ownGamesLocation),
          // What the page itself says about the games, so that going back leads there, and not to everything else.
          GoRoute(
            path: 'finding/:topic',
            builder: (_, state) => TopicScreen(
              state.pathParameters['topic']!,
              group: const UserGames(),
              path: '$ownGamesLocation/finding',
              parent: ownGamesLocation,
              isAboutAll: true,
            ),
            routes: [_report()],
          ),
        ],
      ),
      // The first page led to each of these once. Now they are below the page about the games of the user, so that going
      // back leads there.
      for (final moved in const ['mistakes', 'own', 'insights'])
        for (final rest in const ['', '/:rest(.*)'])
          GoRoute(
            path: '$moved$rest',
            redirect: (_, state) =>
                '${state.uri}'.replaceFirst('/training/$moved', '$ownGamesLocation/$moved'),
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
        path: 'studies',
        builder: (_, _) => const StudiesScreen(),
        routes: [
          GoRoute(
            path: 'folder/:folder',
            builder: (_, state) => StudiesScreen(
              // Another folder is another page, with a search of its own.
              key: ValueKey(state.uri.path),
              folder: state.pathParameters['folder'],
            ),
          ),
          GoRoute(
            path: 'study/:study',
            builder: (_, state) =>
                StudyScreen(state.pathParameters['study']!, key: ValueKey(state.uri.path)),
          ),
          GoRoute(
            path: 'train',
            builder: (_, state) => TrainStudiesScreen(
              key: ValueKey(state.uri),
              studies: state.uri.queryParameters['studies']?.split(' '),
              folder: state.uri.queryParameters['folder'],
            ),
          ),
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
    ],
    books => [
      // Before the books that are PGN files, whose identifiers could be anything.
      GoRoute(
        path: 'diagrams',
        builder: (_, state) => DiagramsScreen(book: state.uri.queryParameters['book']),
      ),
      GoRoute(
        path: 'document/:id',
        builder: (_, state) {
          final asked = state.uri.queryParameters;
          return DocumentScreen(
            state.pathParameters['id']!,
            page: int.tryParse(asked['page'] ?? ''),
            diagram: int.tryParse(asked['diagram'] ?? ''),
            board: _boardBeside,
          );
        },
      ),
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
          pageBuilder: (context, state) => _besideList(context, state.pageKey, _settings(part)),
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
