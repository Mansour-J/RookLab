import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/features/scan/picture_view.dart';
import 'package:rooklab/features/scan/scanned_picture.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/position_words.dart';
import 'package:rooklab/scanner/found_board.dart';

/// Lets the user choose one of several boards: in the picture, or in the list of them.
class ChooseBoard extends StatelessWidget {
  const ChooseBoard({
    super.key,
    required this.pictures,
    required this.onChosen,
    required this.onMark,
  });

  final List<ScannedPicture> pictures;
  final void Function(ScannedPicture picture, FoundBoard board) onChosen;

  /// The right one is not among them.
  final VoidCallback onMark;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final withBoards = [
      for (final picture in pictures)
        if (picture.boards.isNotEmpty) picture,
    ];
    final boards = [
      for (final picture in withBoards)
        for (final board in picture.boards) (picture, board),
    ];
    Widget pictureOf(ScannedPicture picture) => BoardsInPicture(
      image: picture.image,
      boards: [for (final board in picture.boards) board.corners],
      onChosen: (index) => onChosen(picture, picture.boards[index]),
    );
    final list = Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final (index, (picture, board)) in boards.indexed)
          _Board(
            board,
            label: l10n.scanBoardOf(index + 1, boards.length),
            onTap: () => onChosen(picture, board),
          ),
      ],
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
                    children: [
                      for (final picture in withBoards) Expanded(child: pictureOf(picture)),
                    ],
                  ),
                ),
                SizedBox(
                  // Two of them beside each other, if there is room.
                  width: math.min(2 * _Board.width + 12, width * 0.45),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [list, other],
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
            for (final picture in withBoards)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: height * 0.5),
                  child: pictureOf(picture),
                ),
              ),
            Center(child: list),
            const SizedBox(height: 12),
            Center(child: other),
          ],
        );
      },
    );
  }
}

class _Board extends StatelessWidget {
  const _Board(this.board, {required this.label, required this.onTap});

  final FoundBoard board;
  final String label;
  final VoidCallback onTap;

  static const double width = 160;

  @override
  Widget build(BuildContext context) => AsButton(
    child: Semantics(
      hint: board.board.inWords(AppLocalizations.of(context)),
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: width,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                spacing: 6,
                children: [
                  MiniBoard(fen: board.board.fen, size: width - 16, orientation: board.bottom),
                  Text(label, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
