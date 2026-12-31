import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/games/import_dialog.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';

/// Asks for files or text with games, and puts these into the library. Returns their identifiers there, or none if the
/// user has changed their mind. If there are several, a message says how many of them are new.
Future<List<String>> importGames(BuildContext context, WidgetRef ref) async {
  final games = await showImportDialog(context);
  if (games == null || !context.mounted) return const [];
  final added = ref.read(gameLibraryProvider.notifier).add(games);
  if (added.any((it) => it.isNew)) ref.read(countProvider)(Event.sourceAdd(null));
  if (added.length > 1) {
    final l10n = AppLocalizations.of(context);
    final newGames = added.where((it) => it.isNew).length;
    final others = added.length - newGames;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            [l10n.gamesImported(newGames), if (others > 0) l10n.alreadyThere(others)].join('. '),
          ),
        ),
      );
  }
  return [for (final (:id, isNew: _) in added) id];
}
