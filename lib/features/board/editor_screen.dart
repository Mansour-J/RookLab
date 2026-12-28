import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/editor_board.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/board/position_draft.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_text_words.dart';
import 'package:rooklab/notation/position_words.dart';

/// What a tap on a square does.
sealed class _Tool {
  const _Tool();
}

/// Pieces can be dragged.
final class _Hand extends _Tool {
  const _Hand();
}

final class _Eraser extends _Tool {
  const _Eraser();
}

final class _Put extends _Tool {
  const _Put(this.piece);

  final Piece piece;

  @override
  bool operator ==(Object other) => other is _Put && other.piece == piece;

  @override
  int get hashCode => piece.hashCode;
}

/// Sets up any position, to look at it or to play from it. Starts with the one on the board.
class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  late var _draft = PositionDraft.of(ref.read(boardControllerProvider).game.position);
  late Side _orientation = ref.read(boardControllerProvider).orientation;
  _Tool _tool = const _Hand();

  void _change(PositionDraft draft) => setState(() => _draft = draft);

  void _paint(Square square) {
    final piece = switch (_tool) {
      _Put(:final piece) => piece,
      _ => null,
    };
    // A stroke begins with a tap on the same square.
    if (_draft.board.pieceAt(square) == piece) return;
    _change(_draft.put(square, piece));
    SelectionFeedback.give(context);
  }

  void _choose(_Tool tool) {
    setState(() => _tool = tool == _tool ? const _Hand() : tool);
    SelectionFeedback.give(context);
  }

  void _open(Position position) {
    ref.read(boardControllerProvider.notifier).load(Game(position), orientation: _orientation);
    context.go(boardLocation);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Position? position;
    String? problem;
    try {
      position = _draft.finish();
    } on GameTextException catch (exception) {
      problem = exception.explain(l10n);
    }

    final board = EditorBoard(
      board: _draft.board,
      orientation: _orientation,
      semanticLabel: _draft.board.inWords(l10n),
      onMove: (from, to) => _change(_draft.move(from, to)),
      onRemove: (square) => _change(_draft.put(square, null)),
      onDrop: (square, piece) => _change(_draft.put(square, piece)),
      onPaint: _tool is _Hand ? null : _paint,
    );
    final panel = _Panel(
      draft: _draft,
      tool: _tool,
      problem: problem,
      onTool: _choose,
      onChange: _change,
      onOpen: position == null ? null : () => _open(position!),
      onPlay: position == null || !position.hasSomeLegalMoves
          ? null
          : () => ref.read(playFromProvider)(position!, position.turn),
    );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go(boardLocation),
          tooltip: l10n.backToBoard,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(l10n.editPosition),
        actions: [
          IconButton(
            onPressed: () => setState(() => _orientation = _orientation.opposite),
            tooltip: l10n.flipBoard,
            icon: const Icon(Icons.swap_vert),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final Size(:width, :height) = constraints.biggest;
            if (width > height && width >= 600) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox.square(
                      dimension: math.min(height - 16, width - 32 - 24 - 320),
                      child: board,
                    ),
                    const SizedBox(width: 24),
                    SizedBox(width: 320, child: SingleChildScrollView(child: panel)),
                  ],
                ),
              );
            }
            // The board stays in sight while the rest scrolls.
            return Column(
              children: [
                SizedBox.square(
                  dimension: math.min(width, math.max(height - 300, height / 2)),
                  child: board,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      // What the tools paint on would otherwise not end where this does.
                      child: Material(type: MaterialType.transparency, child: panel),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.draft,
    required this.tool,
    required this.problem,
    required this.onTool,
    required this.onChange,
    required this.onOpen,
    required this.onPlay,
  });

  final PositionDraft draft;
  final _Tool tool;

  /// Why the position cannot occur in chess.
  final String? problem;

  final ValueChanged<_Tool> onTool;
  final ValueChanged<PositionDraft> onChange;
  final VoidCallback? onOpen;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rooks = draft.castlingRooks;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (side, extra) in [(Side.white, const _Hand()), (Side.black, const _Eraser())])
            Row(
              children: [
                Expanded(
                  child: _ToolButton(extra, isChosen: tool == extra, onTool: onTool),
                ),
                for (final role in const [
                  Role.king,
                  Role.queen,
                  Role.rook,
                  Role.bishop,
                  Role.knight,
                  Role.pawn,
                ])
                  if (_Put(Piece(color: side, role: role)) case final put)
                    Expanded(
                      child: _ToolButton(put, isChosen: tool == put, onTool: onTool),
                    ),
              ],
            ),
          const SizedBox(height: 12),
          ChoiceBar<Side>(
            choices: [
              (value: Side.white, label: l10n.whiteToMove, icon: null),
              (value: Side.black, label: l10n.blackToMove, icon: null),
            ],
            selected: draft.turn,
            onSelected: (turn) => onChange(draft.withTurn(turn)),
          ),
          if (rooks.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final rook in rooks)
                  _CastlingChip(
                    side: rook.rank == Rank.first ? Side.white : Side.black,
                    isKingside:
                        rook >
                        draft.board.kingOf(rook.rank == Rank.first ? Side.white : Side.black)!,
                    isAllowed: draft.castling.has(rook),
                    onChanged: (isAllowed) =>
                        onChange(draft.withCastling(rook, isAllowed: isAllowed)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => onChange(PositionDraft.of(Chess.initial)),
                child: Text(l10n.startPosition),
              ),
              TextButton(
                onPressed: () => onChange(
                  PositionDraft.of(Chess960.start(math.Random().nextInt(Chess960.count))),
                ),
                child: const Text('Chess960'),
              ),
              TextButton(
                onPressed: () => onChange(PositionDraft.empty),
                child: Text(l10n.emptyBoard),
              ),
            ],
          ),
          if (problem case final problem?) Notice.warning(problem),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.check),
            label: Text(l10n.openPosition),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onPlay,
            icon: const Icon(Icons.play_arrow),
            label: Text(l10n.playFromThisPosition),
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends ConsumerWidget {
  const _ToolButton(this.tool, {required this.isChosen, required this.onTool});

  final _Tool tool;
  final bool isChosen;
  final ValueChanged<_Tool> onTool;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final square = ref.watch(boardDesignProvider).scheme.lightSquare;
    final tool = this.tool;
    final name = switch (tool) {
      _Hand() => l10n.movePieces,
      _Eraser() => l10n.removePieces,
      _Put(piece: Piece(:final color, :final role)) => l10n.pieceOfSide(color.name, role.name),
    };
    return Semantics(
      button: true,
      selected: isChosen,
      label: name,
      excludeSemantics: true,
      onTap: () => onTool(tool),
      child: Tooltip(
        message: name,
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: InkWell(
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            onTap: () => onTool(tool),
            child: Ink(
              height: 48,
              decoration: BoxDecoration(
                // Black pieces cannot be seen on a black screen, so they lie on a square of the board.
                color: switch (tool) {
                  _Put() => square,
                  _ => isChosen ? colors.secondaryContainer : null,
                },
                border: isChosen ? Border.all(color: colors.primary, width: 3) : null,
                borderRadius: const BorderRadius.all(Radius.circular(8)),
              ),
              child: Center(
                child: switch (tool) {
                  _Hand() => const Icon(Icons.pan_tool_outlined),
                  _Eraser() => const Icon(Icons.backspace_outlined),
                  _Put(:final piece) => EditorPiece(piece, size: 36),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Whether a side may still castle to one side.
class _CastlingChip extends StatelessWidget {
  const _CastlingChip({
    required this.side,
    required this.isKingside,
    required this.isAllowed,
    required this.onChanged,
  });

  final Side side;
  final bool isKingside;
  final bool isAllowed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FilterChip(
      label: Text(
        l10n.castlingWith(side.name, isKingside ? 'O-O' : 'O-O-O'),
        semanticsLabel: l10n.spokenCastlingRight(side.name, isKingside ? 'kingside' : 'queenside'),
      ),
      selected: isAllowed,
      onSelected: onChanged,
    );
  }
}
