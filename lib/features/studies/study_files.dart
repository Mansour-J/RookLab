import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/studies/studies.dart';

/// Lets the user save [studies] in one file, one game after the other.
Future<void> saveStudies(BuildContext context, WidgetRef ref, List<Study> studies) async {
  if (studies.isEmpty) return;
  final l10n = AppLocalizations.of(context);
  final messages = ScaffoldMessenger.of(context);
  // Not every system allows these in the name of a file.
  final name = (studies.length == 1 ? studies.single.name : l10n.studies)
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
      .trim();
  final text = [for (final study in studies) writePgn(_named(study))].join('\n\n');
  try {
    await ref.read(saveFileProvider)('$name.pgn', utf8.encode(text));
  } on Exception {
    messages.showSnackBar(SnackBar(content: Text(l10n.saveFailed)));
  }
}

/// Opens the page on which [studies] become a sheet with exercises, with the first position of each to solve.
void printStudies(WidgetRef ref, List<Study> studies, {String? title}) => ref.read(
  openSheetProvider,
)([for (final study in studies) (game: study.game, title: study.name)], title: title);

/// A study as a game that says what it is called, if nobody has said where it was played.
Game _named(Study study) {
  final Game(:start, :tags) = study.game;
  return tags.containsKey('Event')
      ? study.game
      : Game.from(start, tags: {...tags, 'Event': study.name});
}
