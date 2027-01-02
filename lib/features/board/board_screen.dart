import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/board/analysis.dart';
import 'package:rooklab/features/board/board_command.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_controls.dart';
import 'package:rooklab/features/board/board_header.dart';
import 'package:rooklab/features/board/drawing_controls.dart';
import 'package:rooklab/features/board/engine_panel.dart';
import 'package:rooklab/features/board/no_moves.dart';
import 'package:rooklab/features/board/study_bar.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/marks/marks_on_board.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/move_field.dart';
import 'package:rooklab/notation/move_list.dart';
import 'package:rooklab/notation/position_words.dart';

/// A board for playing through a game, for both sides.
class BoardScreen extends ConsumerStatefulWidget {
  const BoardScreen({super.key, required this.onBack});

  /// Leads to the page that opened the board.
  final VoidCallback onBack;

  @override
  ConsumerState<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends ConsumerState<BoardScreen> {
  final _focus = FocusScopeNode(
    debugLabel: 'Board',
    // The Tab key leads on to the navigation, instead of going round in circles here.
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  final _typedMove = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The navigation takes the focus away from a screen that it hides, and does not give it back.
    if (TickerMode.valuesOf(context).enabled) _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    _typedMove.dispose();
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    if (PageKeys.asksForKeys(event)) {
      unawaited(BoardCommand.showKeys.run(context, ref));
      return KeyEventResult.handled;
    }
    final platform = Theme.of(context).platform;
    // An empty field has no use for the arrow keys, so they work on the board.
    final isEditing = _typedMove.text.isNotEmpty;
    for (final command in BoardCommand.values) {
      if (isEditing && command.isForEditing) continue;
      final keys = command.keysOn(platform);
      if (keys.any((key) => key.accepts(event, HardwareKeyboard.instance))) {
        if (command.isPossible(ref.read(boardControllerProvider))) command.run(context, ref);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  /// The move to show with an arrow. Changes much less often than what the engine thinks.
  Move? get _bestMove {
    if (!ref.watch(engineIsOnProvider) || !ref.watch(bestMoveArrowProvider)) return null;
    return ref.watch(analysisProvider.select((it) => it.evaluation?.best.moves.first));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (game, orientation, hasMoveField, pen) = ref.watch(
      boardControllerProvider.select(
        (state) => (state.game, state.orientation, state.hasMoveField, state.pen),
      ),
    );
    final hasEngine = ref.watch(engineIsOnProvider);
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    // Held upright, a phone has no width to spare.
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;

    final controller = ref.read(boardControllerProvider.notifier);
    Widget moveField() => MoveField(
      controller: _typedMove,
      position: game.position,
      problem: game.status is GameOver ? l10n.gameIsOver : null,
      onMove: controller.play,
      onClose: controller.hideMoveField,
    );

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: switch (WindowSize.forWidth(shortestSide)) {
            _ when fillsWidth => EdgeInsets.zero,
            WindowSize.compact => const EdgeInsets.all(8),
            _ => const EdgeInsets.all(24),
          },
          child: FocusScope(
            node: _focus,
            autofocus: true,
            onKeyEvent: _onKeyEvent,
            child: BoardLayout(
              header: BoardHeader(onBack: widget.onBack),
              evaluationBar: hasEngine ? const _EvaluationBar() : null,
              engine: hasEngine ? const EnginePanel() : null,
              board: BoardView(
                arrow: _bestMove,
                marks: marksOn(context, ref, game, MarkPlace.analysing, isInFront: true),
                drawings: game.current.drawings,
                isDrawing: pen != null,
                onDraw: controller.draw,
                position: game.position,
                lastMove: game.moves.lastOrNull?.onBoard,
                orientation: orientation,
                borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
                semanticLabel: l10n.boardDescription(
                  game.status.headline(l10n),
                  game.position.board.inWords(l10n),
                ),
                // As on Lichess. Undo brings them back.
                onIdleTap: controller.clearDrawings,
                onStep: (offset) => offset < 0 ? controller.back() : controller.forward(),
                onMove: game.status is GameOngoing
                    ? ref.read(boardControllerProvider.notifier).play
                    : null,
              ),
              controls: switch (null) {
                _ when pen != null => DrawingControls(pen),
                _ when context.hasMouse => Column(children: [moveField(), const BoardControls()]),
                // There is little room on a phone, where the keyboard of the system comes up as well.
                _ when hasMoveField => moveField(),
                _ => const BoardControls(),
              },
              // The field and the buttons. The two never are together on a phone.
              controlsHeight: context.hasMouse ? 96 : 56,
              moves: WithStudyBar(
                builder: (bar) => MoveList(
                  game: game,
                  onOpen: ref.read(boardControllerProvider.notifier).goTo,
                  header: bar,
                  placeholder: const NoMoves(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Follows the engine without rebuilding the whole screen.
class _EvaluationBar extends ConsumerWidget {
  const _EvaluationBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) => EvaluationBar(
    score: ref.watch(analysisProvider.select((it) => it.evaluation?.best.score)),
    orientation: ref.watch(boardControllerProvider.select((state) => state.orientation)),
  );
}
