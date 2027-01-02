import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/find_games.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/share/share_position.dart';
import 'package:rooklab/studies/keep_studies.dart';

/// What can be done with a position that comes from a picture.
class PositionActions extends ConsumerWidget {
  const PositionActions(this.board, {super.key, required this.onUsed});

  /// Null while it is not possible in chess.
  final CorrectedBoard? board;

  /// Gets the board whenever something is done with it.
  final void Function(CorrectedBoard board) onUsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    VoidCallback? withBoard(void Function(CorrectedBoard board) action) => switch (board) {
      null => null,
      final board => () {
        onUsed(board);
        action(board);
      },
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        FilledButton.icon(
          onPressed: withBoard((it) => ref.read(openOnBoardProvider)(Game(it.position), it.bottom)),
          icon: const Icon(Icons.check),
          label: Text(l10n.openPosition),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (icon, label, action) in [
              (
                Icons.play_arrow,
                l10n.playFromThisPosition,
                board?.position.hasSomeLegalMoves ?? false
                    ? withBoard((it) => ref.read(playFromProvider)(it.position, it.position.turn))
                    : null,
              ),
              (
                Icons.bookmark_add_outlined,
                l10n.studyKeep,
                withBoard(
                  (it) => unawaited(
                    ref.read(keepStudiesProvider)([
                      (name: l10n.scanStudyName, game: Game(it.position), side: it.bottom),
                    ]),
                  ),
                ),
              ),
              (
                Icons.manage_search,
                l10n.findInGames,
                withBoard((it) => ref.read(findGamesProvider)(it.position)),
              ),
              (
                Icons.share_outlined,
                l10n.shareTitle,
                withBoard(
                  (it) => unawaited(showShareDialog(context, Game(it.position), it.bottom)),
                ),
              ),
            ])
              OutlinedButton.icon(onPressed: action, icon: Icon(icon), label: Text(label)),
          ],
        ),
      ],
    );
  }
}
