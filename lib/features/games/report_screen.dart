import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/features/games/explain_panel.dart';
import 'package:rooklab/features/games/position_games.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/games/report_summary.dart';
import 'package:rooklab/features/games/review_panel.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/marks/marks_on_board.dart';
import 'package:rooklab/notation/copy_text.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/notation/move_list.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/notation/position_words.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/storage/training_table.dart';

/// One game, with a report on how it went.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen(this.id, {super.key, this.ply, this.isOnTop = false});

  final String id;

  /// After how many moves the game opens, if it is to open at a mistake.
  final int? ply;

  /// Whether it is on top of what the user was doing, and not of a list of games.
  final bool isOnTop;

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  String get id => widget.id;

  @override
  void initState() {
    super.initState();
    // Before the first frame, but not while the page is being built.
    if (widget.ply case final ply?) {
      Future.microtask(() {
        if (mounted && ref.read(reportProvider(id)) != null) {
          ref.read(reportProvider(id).notifier).goToMove(ply);
        }
      });
    }
  }

  /// Room for the chart, below the tabs and the first line of the explanation.
  static const _minReportHeight = 200.0;

  Score? _scoreOf(ReportState state) {
    final report = state.report;
    if (report == null) return null;
    final index = state.index;
    return index == 0 ? report.start.score : report.moves[index - 1].after.score;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(reportProvider(id));
    if (state == null) return const _NoGame();

    final controller = ref.read(reportProvider(id).notifier);
    if (state.isPractising) {
      // Going back leads to the report first.
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) controller.stopPractice();
        },
        child: PracticeView(
          moments: [
            for (final move in state.keyMoments)
              (
                move: move,
                limit: state.report!.limit,
                gameId: id,
                title: state.game.tags.players ?? l10n.game,
                ply: state.report!.moves.indexOf(move) + 1,
                user: state.side,
              ),
          ],
          onFinished: (_, outcome) => ref.read(countProvider)(
            Event.exerciseFinish(
              TrainingKind.mistake,
              isSolved: outcome.isSolved,
              place: ExercisePlace.report,
            ),
          ),
          onShowInGame: (moment) => controller
            ..goToMove(moment.ply)
            ..stopPractice(),
          onClose: controller.stopPractice,
        ),
      );
    }

    final game = state.game;
    final steps = controller.stepsIn(game);
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;

    final screen = Scaffold(
      body: SafeArea(
        child: Padding(
          padding: switch (WindowSize.forWidth(shortestSide)) {
            _ when fillsWidth => EdgeInsets.zero,
            WindowSize.compact => const EdgeInsets.all(8),
            _ => const EdgeInsets.all(24),
          },
          child: BoardLayout(
            header: _Header(id, state, isOnTop: widget.isOnTop),
            evaluationBar: state.report == null
                ? null
                : EvaluationBar(score: _scoreOf(state), orientation: state.orientation),
            engine: state.report == null ? null : ReviewPanel(id),
            // On a phone, the most important of it is on a line above the tabs.
            hasEngineBelow: !fillsWidth,
            board: BoardView(
              position: game.position,
              lastMove: game.moves.lastOrNull?.onBoard,
              onStep: steps.step,
              canSwipe: true,
              arrow: state.arrows.best,
              warning: state.arrows.bad,
              marks: marksOn(context, ref, game, MarkPlace.analysing),
              drawings: game.current.drawings,
              orientation: state.orientation,
              borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
              semanticLabel: l10n.boardDescription(
                game.status.headline(l10n),
                game.position.board.inWords(l10n),
              ),
            ),
            controls: _Controls(id, state),
            moves: _Tabs(id, state, startsWithWhy: widget.ply != null),
            movesBelow: fillsWidth
                ? _Tabs(id, state, startsWithWhy: widget.ply != null, hasLine: true)
                : null,
            minMovesHeight: _minReportHeight,
          ),
        ),
      ),
    );
    return PageShortcuts(
      keys: [
        ...steps.keys(l10n),
        if (state.keyMoments.isNotEmpty) ...[
          PageKey(const [Keys.up], l10n.previousMistake, controller.toMomentFrom(state, -1)),
          PageKey(const [Keys.down], l10n.nextMistake, controller.toMomentFrom(state, 1)),
        ],
        PageKey(const [Keys.flip], l10n.flipBoard, controller.flip),
      ],
      child: screen,
    );
  }
}

class _NoGame extends StatelessWidget {
  const _NoGame();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.reportGone),
            TextButton(onPressed: () => context.go('/games'), child: Text(l10n.backToGames)),
          ],
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header(this.id, this.state, {required this.isOnTop});

  final String id;
  final ReportState state;
  final bool isOnTop;

  /// The whole game as text, with what the engine found.
  String _pgn(WidgetRef ref) {
    final source = ref.read(gameLibraryProvider.notifier).read(id)!;
    return writePgn(state.report?.annotate(source.game, writeScores: true) ?? source.game);
  }

  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final tags = state.game.tags;
    final name = [
      for (final tag in ['White', 'Black', 'Date'])
        if (tags[tag] case final value? when value.isNotEmpty && !value.contains('?')) value,
    ].join(' - ').replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '_');
    String? message;
    try {
      final isSaved = await ref.read(saveFileProvider)(
        '${name.isEmpty ? l10n.game : name}.pgn',
        utf8.encode(_pgn(ref)),
      );
      if (isSaved) message = l10n.gameSaved;
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while saving a game as a file');
      message = l10n.saveFailed;
    }
    if (message == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tags = state.game.tags;
    final direction = Directionality.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Row(
        children: [
          IconButton(
            // Back to the list or the exercise from which it was opened.
            onPressed: () => context.canPop() ? context.pop() : context.go('/games'),
            tooltip: isOnTop ? l10n.back : l10n.backToGames,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tags.players ?? l10n.game,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                if (tags.occasion(l10n) case final occasion?)
                  Text(
                    occasion,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          // A menu opens in the reading direction, but the button is at the end of the line.
          Directionality(
            textDirection: switch (direction) {
              TextDirection.ltr => TextDirection.rtl,
              TextDirection.rtl => TextDirection.ltr,
            },
            child: MenuAnchor(
              menuChildren: [
                for (final (icon, label, action) in [
                  (
                    Icons.grid_on,
                    l10n.openOnBoard,
                    () => ref.read(openOnBoardProvider)(state.game, state.orientation),
                  ),
                  if (state.game.position.hasSomeLegalMoves)
                    (
                      Icons.play_arrow,
                      l10n.playOnFromHere,
                      () => ref.read(playFromProvider)(
                        state.game.position,
                        state.side ?? state.game.position.turn,
                      ),
                    ),
                  (
                    Icons.manage_search,
                    l10n.findInGames,
                    () => unawaited(showPositionGames(context, state.game.position)),
                  ),
                  if (state.report != null)
                    (
                      Icons.query_stats,
                      l10n.analyseAgain,
                      () =>
                          ref.read(gameAnalyserProvider.notifier)
                          // Never less than there is.
                          .analyse([id], kind: state.report!.isDeep ? ReportKind.deep : null),
                    ),
                  (Icons.copy, l10n.copyGame, () => copyText(context, _pgn(ref), l10n.gameCopied)),
                  (Icons.save_alt, l10n.saveGame, () => unawaited(_save(context, ref))),
                ])
                  Directionality(
                    textDirection: direction,
                    child: AsButton(
                      child: MenuItemButton(
                        onPressed: action,
                        leadingIcon: Icon(icon),
                        child: Text(label),
                      ),
                    ),
                  ),
              ],
              builder: (context, menu, _) => IconButton(
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                tooltip: l10n.moreActions,
                icon: const Icon(Icons.more_vert),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls(this.id, this.state);

  final String id;
  final ReportState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(reportProvider(id).notifier);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final button in [
            ...controller.stepsIn(state.game).buttons(context),
            IconButton(
              onPressed: controller.flip,
              tooltip: withKey(context, l10n.flipBoard, Keys.flip),
              icon: const Icon(Icons.swap_vert),
            ),
          ])
            Expanded(child: button),
        ],
      ),
    );
  }
}

/// The report, what there is to say about the last move, and all moves. There is not room for everything
/// on a phone.
class _Tabs extends ConsumerWidget {
  const _Tabs(this.id, this.state, {required this.startsWithWhy, this.hasLine = false});

  final String id;
  final ReportState state;

  /// Whether the user came here to look at a mistake.
  final bool startsWithWhy;

  /// Whether how the last move was has no other place.
  final bool hasLine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasReport = state.report != null;
    return DefaultTabController(
      // The number of tabs cannot change.
      key: ValueKey(hasReport),
      length: hasReport ? 3 : 2,
      initialIndex: hasReport && startsWithWhy ? 1 : 0,
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            // In a very small window, what is on the tab matters more.
            if (hasLine &&
                hasReport &&
                constraints.maxHeight >= ReviewLine.heightOf(context) + 2 * kTextTabBarHeight) ...[
              ReviewLine(id, onWhy: () => DefaultTabController.of(context).animateTo(1)),
              const Divider(height: 1),
            ],
            if (constraints.maxHeight >= 2 * kTextTabBarHeight)
              TabBar(
                tabs: [
                  Tab(text: l10n.reportTab),
                  if (hasReport) Tab(text: l10n.whyTab),
                  Tab(text: l10n.movesTab),
                ],
              ),
            Expanded(
              child: TabBarView(
                children: [
                  ReportSummary(id, onMoment: () => DefaultTabController.of(context).animateTo(1)),
                  if (hasReport) ExplainPanel(id),
                  MoveList(game: state.game, onOpen: ref.read(reportProvider(id).notifier).goTo),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
