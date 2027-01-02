import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/choose_games.dart';
import 'package:rooklab/notation/load_dialog.dart';
import 'package:rooklab/pictures/scan_page.dart';

/// What the dialog that loads a game can do with pictures.
PictureWays picturesFor(BuildContext context, WidgetRef ref) =>
    (scan: () => context.go(scanLocation), paste: ref.read(openPastedPictureProvider));

/// A button for the pages that lead to the board, with the ways to begin there. The app gives it to
/// those pages, because they do not know this feature.
class BoardMenu extends ConsumerWidget {
  const BoardMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasGame = ref.watch(boardControllerProvider.select((state) => !state.isNewGame));
    BoardController controller() => ref.read(boardControllerProvider.notifier);

    Future<void> load() async {
      final game = await showLoadDialog(
        context,
        chooseFiles: ref.read(chooseGameTextsProvider),
        pictures: picturesFor(context, ref),
      );
      if (game == null || !context.mounted) return;
      controller().load(game);
      context.go(boardLocation);
    }

    return MenuAnchor(
      menuChildren: [
        for (final (icon, label, action) in [
          if (hasGame) (Icons.history, l10n.continueOnBoard, () => context.go(boardLocation)),
          (
            Icons.grid_on_outlined,
            l10n.newBoard,
            () {
              controller().newGame();
              context.go(boardLocation);
            },
          ),
          (Icons.file_open_outlined, l10n.load, load),
          (Icons.document_scanner_outlined, l10n.scanTitle, () => context.go(scanLocation)),
          (Icons.edit_outlined, l10n.editPosition, () => context.go(editorLocation)),
        ])
          AsButton(
            child: MenuItemButton(
              onPressed: action,
              leadingIcon: Icon(icon),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Text(label),
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => TextButton.icon(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.grid_on_outlined),
        label: Text(l10n.destinationBoard),
      ),
    );
  }
}
