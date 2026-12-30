import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';

/// Asks to which repertoire the moves up to the position on the board should be added, and adds them.
///
/// A new one is for the side that the board is seen from, unless the user chooses the other.
Future<void> addToRepertoire(
  BuildContext context,
  WidgetRef ref,
  Game game,
  Side orientation,
) async {
  final l10n = AppLocalizations.of(context);
  final controller = ref.read(savedRepertoiresProvider.notifier);
  final chosen = await showDialog<({SavedRepertoire? saved, Side side})>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(l10n.addToRepertoire),
      children: [
        for (final saved in ref.read(savedRepertoiresProvider))
          if (saved.repertoire.game.start.position == game.start.position)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, (saved: saved, side: saved.repertoire.side)),
              child: Text(saved.name),
            ),
        for (final side in [orientation, orientation.opposite])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, (saved: null, side: side)),
            child: Text(side == Side.white ? l10n.newWhiteRepertoire : l10n.newBlackRepertoire),
          ),
      ],
    ),
  );
  if (chosen == null) return;
  final (:saved, :side) = chosen;
  final VoidCallback undo;
  if (saved == null) {
    final id = controller.add(
      side == Side.white ? l10n.whiteRepertoire : l10n.blackRepertoire,
      Repertoire(side, Game(game.start.position)).withMoves(game.moves),
    );
    undo = () => controller.delete(id);
  } else {
    controller.change(saved.id, saved.repertoire.withMoves(game.moves).game);
    undo = () => controller.change(saved.id, saved.repertoire.game);
  }
  if (context.mounted) {
    showWithUndo(context, l10n.movesKept, label: l10n.undo, onUndo: undo);
  }
}
