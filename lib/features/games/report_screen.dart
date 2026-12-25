import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/games/practice_panel.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/games/report_summary.dart';
import 'package:rooklab/features/games/review_panel.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/notation/move_list.dart';
import 'package:rooklab/notation/position_words.dart';

/// Opens a game on the Board screen, which this feature knows nothing about. The app says how.
final openOnBoardProvider = Provider<void Function(Game game, Side orientation)>(
  (ref) => throw StateError('openOnBoardProvider has no value until the app overrides it.'),
);

/// One game, with a report on how it went.
class ReportScreen extends ConsumerWidget {
  const ReportScreen(this.id, {super.key});

  final String id;

  /// Room for the chart, below the tabs and the first line of the explanation.
  static const _minReportHeight = 200.0;

  Score? _scoreOf(ReportState state) {
    final report = state.report;
    if (report == null) return null;
    final index = state.index;
    return index == 0 ? report.start.score : report.moves[index - 1].after.score;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(reportProvider(id));
    if (state == null) return const _NoGame();

    final controller = ref.read(reportProvider(id).notifier);
    final practice = state.practice;
    final game = state.shown;
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;
    final canMove = practice != null && !practice.isDone && !practice.isChecking && game.isAtStart;

    final screen = Scaffold(
      body: SafeArea(
        child: Padding(
          padding: switch (WindowSize.forWidth(shortestSide)) {
            _ when fillsWidth => EdgeInsets.zero,
            WindowSize.compact => const EdgeInsets.all(8),
            _ => const EdgeInsets.all(24),
          },
          child: BoardLayout(
            header: _Header(id, state),
            evaluationBar: practice != null || state.report == null
                ? null
                : EvaluationBar(score: _scoreOf(state), orientation: state.orientation),
            engine: practice != null || state.report == null ? null : ReviewPanel(id),
            board: BoardView(
              position: game.position,
              lastMove: game.moves.lastOrNull?.onBoard,
              orientation: state.orientation,
              borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
              semanticLabel: l10n.boardDescription(
                game.status.headline(l10n),
                game.position.board.inWords(l10n),
              ),
              onMove: canMove && game.status is GameOngoing ? controller.attempt : null,
            ),
            controls: practice == null ? _Controls(id, state) : PracticeControls(id, practice),
            moves: practice == null ? _Tabs(id, state) : PracticePanel(practice),
            minMovesHeight: _minReportHeight,
          ),
        ),
      ),
    );
    if (practice != null) {
      // Going back ends the practice first.
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) controller.stopPractice();
        },
        child: screen,
      );
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): controller.back,
        const SingleActivator(LogicalKeyboardKey.arrowRight): controller.forward,
        const SingleActivator(LogicalKeyboardKey.home): controller.toStart,
        const SingleActivator(LogicalKeyboardKey.end): controller.toEnd,
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => controller.toKeyMoment(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => controller.toKeyMoment(1),
      },
      child: Focus(autofocus: true, child: screen),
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
  const _Header(this.id, this.state);

  final String id;
  final ReportState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final practice = state.practice;
    final tags = state.game.tags;
    final direction = Directionality.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Row(
        children: [
          if (practice == null)
            IconButton(
              onPressed: () => context.go('/games'),
              tooltip: l10n.backToGames,
              icon: const Icon(Icons.arrow_back),
            )
          else
            IconButton(
              onPressed: ref.read(reportProvider(id).notifier).stopPractice,
              tooltip: l10n.stopPractising,
              icon: const Icon(Icons.close),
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
                if (tags.occasion case final occasion?)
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
          if (practice == null)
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
                    if (state.report != null)
                      (
                        Icons.query_stats,
                        l10n.analyseAgain,
                        () => ref.read(gameAnalyserProvider.notifier).analyse([id]),
                      ),
                  ])
                    Directionality(
                      textDirection: direction,
                      child: MenuItemButton(
                        onPressed: action,
                        leadingIcon: Icon(icon),
                        child: Text(label),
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
    final Game(:isAtStart, :isAtEnd) = state.game;
    bool has(int offset) => controller.keyMomentFrom(state, offset) != null;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final (icon, label, action) in [
            (Icons.first_page, l10n.firstPosition, isAtStart ? null : controller.toStart),
            (Icons.chevron_left, l10n.previousMove, isAtStart ? null : controller.back),
            (Icons.chevron_right, l10n.nextMove, isAtEnd ? null : controller.forward),
            (Icons.last_page, l10n.lastPosition, isAtEnd ? null : controller.toEnd),
            if (state.report != null) ...[
              (
                Icons.keyboard_double_arrow_left,
                l10n.previousMistake,
                has(-1) ? () => controller.toKeyMoment(-1) : null,
              ),
              (
                Icons.keyboard_double_arrow_right,
                l10n.nextMistake,
                has(1) ? () => controller.toKeyMoment(1) : null,
              ),
            ],
            (Icons.swap_vert, l10n.flipBoard, controller.flip),
          ])
            Expanded(
              child: IconButton(onPressed: action, tooltip: label, icon: Icon(icon)),
            ),
        ],
      ),
    );
  }
}

/// The report and the moves. There is not room for both on a phone.
class _Tabs extends ConsumerWidget {
  const _Tabs(this.id, this.state);

  final String id;
  final ReportState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return DefaultTabController(
      length: 2,
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            // In a very small window, what is on the tab matters more.
            if (constraints.maxHeight >= 2 * kTextTabBarHeight)
              TabBar(
                tabs: [
                  Tab(text: l10n.reportTab),
                  Tab(text: l10n.movesTab),
                ],
              ),
            Expanded(
              child: TabBarView(
                children: [
                  ReportSummary(id),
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
