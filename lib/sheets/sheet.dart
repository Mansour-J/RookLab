import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/sheets/make_sheet.dart';
import 'package:rooklab/sheets/paper.dart';

/// An exercise on a sheet of paper.
typedef SheetEntry = ({
  /// The diagram has its first position, and the solution its moves with all variations. Its tags say who played.
  Game game,

  /// Above the diagram, such as the name of a study.
  String? title,
});

/// How a sheet looks.
final class SheetOptions {
  const SheetOptions({
    this.perPage = 6,
    this.showsPlayers = false,
    this.hasLines = true,
    this.hasSolutions = true,
    this.isSeenFromTurn = false,
    this.header = '',
    this.footer = '',
  });

  /// What can be chosen for [perPage].
  static const perPageChoices = [1, 2, 4, 6, 9, 12];

  final int perPage;

  /// Who played the game, where and when.
  final bool showsPlayers;

  /// Room to write the solution below each diagram.
  final bool hasLines;

  /// On pages of their own, at the end.
  final bool hasSolutions;

  /// Whether the side to move is at the bottom. Otherwise it is always White.
  final bool isSeenFromTurn;

  /// At the top and the bottom of every page.
  final String header;
  final String footer;
}

/// Makes a PDF of exercises. Tests replace it.
typedef MakeSheet = Future<Uint8List> Function(List<SheetEntry> entries, SheetOptions options);

final makeSheetProvider = Provider<MakeSheet>(
  (ref) =>
      (entries, options) => makeSheetPdf(entries, options, paper: ref.read(paperProvider)),
);
