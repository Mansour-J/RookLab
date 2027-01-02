import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_text_words.dart';
import 'package:rooklab/setup/position_draft.dart';
import 'package:rooklab/setup/setup_board.dart';
import 'package:rooklab/setup/setup_options.dart';
import 'package:rooklab/setup/setup_tool.dart';

/// Sets up any position, to look at it or to play from it. Starts with the one on the board.
class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  late var _draft = PositionDraft.of(ref.read(boardControllerProvider).game.position);
  late Side _orientation = ref.read(boardControllerProvider).orientation;
  SetupTool _tool = const HandTool();

  void _change(PositionDraft draft) => setState(() => _draft = draft);

  void _choose(SetupTool tool) {
    setState(() => _tool = tool);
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

    final board = SetupBoard(
      draft: _draft,
      orientation: _orientation,
      tool: _tool,
      onChanged: _change,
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

    return PageFrame(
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
      ],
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
                      constraints: BoxConstraints(maxWidth: PageWidth.choices.pixels),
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
  final SetupTool tool;

  /// Why the position cannot occur in chess.
  final String? problem;

  final ValueChanged<SetupTool> onTool;
  final ValueChanged<PositionDraft> onChange;
  final VoidCallback? onOpen;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SetupTools(selected: tool, onSelected: onTool),
          const SizedBox(height: 12),
          SetupOptions(draft: draft, onChanged: onChange),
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
