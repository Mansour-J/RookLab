import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_controls.dart';
import 'package:rooklab/features/board/board_header.dart';
import 'package:rooklab/features/board/board_shortcut.dart';
import 'package:rooklab/features/board/game_status_text.dart';
import 'package:rooklab/features/board/move_list.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A board for playing through a game, for both sides.
class BoardScreen extends ConsumerStatefulWidget {
  const BoardScreen({super.key});

  @override
  ConsumerState<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends ConsumerState<BoardScreen> {
  final _focus = FocusScopeNode(
    debugLabel: 'Board',
    // The Tab key leads on to the navigation, instead of going round in circles here.
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The navigation takes the focus away from a screen that it hides, and does not give it back.
    if (TickerMode.valuesOf(context).enabled) _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    final platform = Theme.of(context).platform;
    for (final shortcut in BoardShortcut.values) {
      final keys = shortcut.keysOn(platform);
      if (keys.any((key) => key.accepts(event, HardwareKeyboard.instance))) {
        _do(shortcut);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _do(BoardShortcut shortcut) {
    final controller = ref.read(boardControllerProvider.notifier);
    switch (shortcut) {
      case BoardShortcut.back:
        controller.back();
      case BoardShortcut.forward:
        controller.forward();
      case BoardShortcut.previousVariation:
        controller.previousVariation();
      case BoardShortcut.nextVariation:
        controller.nextVariation();
      case BoardShortcut.toStart:
        controller.toStart();
      case BoardShortcut.toEnd:
        controller.toEnd();
      case BoardShortcut.undo:
        controller.undo();
      case BoardShortcut.redo:
        controller.redo();
      case BoardShortcut.flip:
        controller.flip();
      case BoardShortcut.newGame:
        controller.newGame();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (game, orientation) = ref.watch(
      boardControllerProvider.select((state) => (state.game, state.orientation)),
    );
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    // Held upright, a phone has no width to spare.
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;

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
              header: const BoardHeader(),
              board: BoardView(
                position: game.position,
                lastMove: game.moves.lastOrNull?.onBoard,
                orientation: orientation,
                borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
                semanticLabel: l10n.boardDescription(game.status.headline(l10n)),
                onMove: game.status is GameOngoing
                    ? ref.read(boardControllerProvider.notifier).play
                    : null,
              ),
              controls: const BoardControls(),
              moves: const MoveList(),
            ),
          ),
        ),
      ),
    );
  }
}
