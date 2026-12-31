import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/entry_tile.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/own_games_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

/// Whether the user has done nothing yet that this page could go on with: no training of any kind, no sets, no
/// repertoire, and no games.
final isNewUserProvider = Provider.autoDispose<bool>((ref) {
  final hasTrained = ref.watch(
    trainingProvider.select(
      (state) =>
          !state.isEmpty || TrainingKind.values.any((kind) => state.reviews(kind).isNotEmpty),
    ),
  );
  return !hasTrained &&
      ref.watch(runsProvider).values.every((it) => it.best == null && it.open == null) &&
      ref.watch(spacedProvider).isEmpty &&
      ref.watch(woodpeckerProvider).isEmpty &&
      ref.watch(savedRepertoiresProvider).isEmpty &&
      ref.watch(gameLibraryProvider).isEmpty &&
      ref.watch(knownPlayersProvider).isEmpty;
});

/// Asks somebody who is here for the first time where they want to start, instead of telling them that there is nothing
/// to repeat.
class FirstStart extends StatelessWidget {
  const FirstStart({super.key, required this.openBoard});

  final void Function(BuildContext context) openBoard;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupTitle(l10n.whereToStart),
        InColumns(
          minWidth: 320,
          gap: 8,
          isEven: true,
          children: [
            for (final (icon, accent, title, text, open) in [
              (
                Icons.insights,
                Accent.brick,
                l10n.ownGamesTitle,
                l10n.startWithOwnGames,
                () => context.go(ownGamesLocation),
              ),
              (
                Icons.extension_outlined,
                Accent.blue,
                l10n.startWithPuzzle,
                l10n.startWithPuzzleIntro,
                () => context.go('/training/puzzles'),
              ),
              (
                Icons.smart_toy_outlined,
                Accent.petrol,
                l10n.startWithGame,
                l10n.startWithGameIntro,
                () => context.go('/play'),
              ),
              (
                Icons.account_tree_outlined,
                Accent.green,
                l10n.startWithOpening,
                l10n.startWithOpeningIntro,
                () => context.go('/training/openings'),
              ),
              (
                Icons.grid_on_outlined,
                Accent.plum,
                l10n.startWithBoard,
                l10n.startWithBoardIntro,
                () => openBoard(context),
              ),
            ])
              EntryTile(
                icon: icon,
                accent: accent,
                title: title,
                text: text,
                hasArrow: true,
                onTap: open,
              ),
          ],
        ),
      ],
    );
  }
}
