import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/features/scan/picture_view.dart';
import 'package:rooklab/features/scan/scanned_board.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/position_words.dart';

/// Lets the user choose one of several boards, or those to keep: in the picture, or in the list of them.
class ChooseBoard extends StatelessWidget {
  const ChooseBoard({
    super.key,
    required this.boards,
    required this.chosen,
    required this.onTap,
    required this.onSeveral,
    required this.onMark,
  });

  /// Those of the same picture are one after the other.
  final List<ScannedBoard> boards;

  /// The ones to keep. Null while the user looks for one.
  final Set<ScannedBoard>? chosen;

  final ValueChanged<ScannedBoard> onTap;

  /// The user wants to keep more than one.
  final VoidCallback onSeveral;

  /// The right one is not among them.
  final VoidCallback onMark;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final chosen = this.chosen;

    /// Only a position that is possible in chess can be kept.
    bool canChoose(ScannedBoard board) => chosen == null || board.draft.check(l10n).board != null;

    final pictures = [
      for (final image in {for (final board in boards) board.image})
        if ([
              for (final board in boards)
                if (board.image == image) board,
            ]
            case final inside)
          BoardsInPicture(
            image: image,
            boards: [for (final board in inside) board.found.corners],
            chosen: chosen == null
                ? null
                : {
                    for (final (index, board) in inside.indexed)
                      if (chosen.contains(board)) index,
                  },
            onChosen: (index) {
              if (canChoose(inside[index])) onTap(inside[index]);
            },
          ),
    ];
    final list = Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final (index, board) in boards.indexed)
          _Board(
            board,
            label: l10n.scanBoardOf(index + 1, boards.length),
            isChosen: chosen?.contains(board),
            onTap: canChoose(board) ? () => onTap(board) : null,
          ),
      ],
    );
    final several = OutlinedButton.icon(
      onPressed: onSeveral,
      icon: const Icon(Icons.bookmark_add_outlined),
      label: Text(l10n.scanKeepSeveral),
    );
    final other = TextButton.icon(
      onPressed: onMark,
      icon: const Icon(Icons.crop),
      label: Text(l10n.scanAnotherPart),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final Size(:width, :height) = constraints.biggest;
        if (width > height && width >= 600) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Expanded(
                  child: Column(
                    spacing: 12,
                    children: [for (final picture in pictures) Expanded(child: picture)],
                  ),
                ),
                SizedBox(
                  // Two of them beside each other, if there is room.
                  width: math.min(2 * _Board.width + 12, width * 0.45),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [if (chosen == null) several, list, if (chosen == null) other],
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          children: [
            for (final picture in pictures)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: height * 0.5),
                  child: picture,
                ),
              ),
            if (chosen == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Center(child: several),
              ),
            Center(child: list),
            if (chosen == null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Center(child: other),
              ),
          ],
        );
      },
    );
  }
}

class _Board extends StatelessWidget {
  const _Board(this.board, {required this.label, required this.isChosen, required this.onTap});

  final ScannedBoard board;
  final String label;

  /// Null while the user looks for one.
  final bool? isChosen;

  /// Null if it cannot be chosen.
  final VoidCallback? onTap;

  static const double width = 160;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ThemeData(:colorScheme, :textTheme) = Theme.of(context);
    final ScannedBoard(:draft, :isSeen) = board;
    final isChosen = this.isChosen;
    final note = draft.check(l10n).board == null
        ? l10n.scanToCorrect
        : draft.unsure.isNotEmpty && !isSeen
        ? l10n.scanToCheck(draft.unsure.size)
        : null;
    return AsButton(
      isSelected: isChosen,
      child: Semantics(
        hint: draft.pieces.board.inWords(l10n),
        child: Card(
          margin: EdgeInsets.zero,
          color: (isChosen ?? false) ? colorScheme.secondaryContainer : null,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: width,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  spacing: 6,
                  children: [
                    MiniBoard(
                      fen: draft.pieces.board.fen,
                      size: width - 16,
                      orientation: draft.bottom,
                    ),
                    if (isChosen != null && onTap != null)
                      Row(
                        children: [
                          ExcludeSemantics(
                            child: IgnorePointer(
                              child: Checkbox(
                                value: isChosen,
                                onChanged: (_) {},
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ),
                          Expanded(child: Text(label)),
                        ],
                      )
                    else
                      Text(label, textAlign: TextAlign.center),
                    if (note != null)
                      Text(
                        note,
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
