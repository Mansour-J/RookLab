import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/guess_setup.dart';
import 'package:rooklab/setup/check_draft.dart';
import 'package:rooklab/setup/position_draft.dart';

/// What the user has made of a board that was found, which need not be possible in chess yet.
final class BoardDraft {
  const BoardDraft._(this.pieces, this.bottom, this.unsure);

  BoardDraft.of(FoundBoard found)
    : this._(
        PositionDraft.from(guessSetup(found)),
        found.bottom,
        SquareSet.fromSquares([
          for (final (index, square) in found.squares.indexed)
            if (square.certainty < _certain) Square(index),
        ]),
      );

  final PositionDraft pieces;
  final Side bottom;

  /// The squares to look at, until the user changes them.
  final SquareSet unsure;

  /// What is less certain than this should be looked at.
  static const _certain = 0.9;

  bool get isEmpty => pieces.board.occupied.isEmpty;

  BoardDraft withPieces(PositionDraft pieces) => BoardDraft._(
    pieces,
    bottom,
    SquareSet.fromSquares(
      unsure.squares.where((it) => pieces.board.pieceAt(it) == this.pieces.board.pieceAt(it)),
    ),
  );

  /// The picture stays as it is, so what was on a1 is on h8 when the other side is at the [bottom].
  BoardDraft withBottom(Side bottom) => bottom == this.bottom
      ? this
      : BoardDraft._(
          pieces.turned(),
          bottom,
          SquareSet.fromSquares(unsure.squares.map((it) => Square(Square.h8 - it))),
        );

  /// The position, or why it cannot occur in chess.
  ({CorrectedBoard? board, String? problem}) check(AppLocalizations l10n) {
    final (:position, :problem) = pieces.check(l10n);
    return (
      board: position == null ? null : (position: position, bottom: bottom),
      problem: problem,
    );
  }
}

/// A board in a picture, with what the user has made of it so far.
final class ScannedBoard {
  ScannedBoard(this.image, this.found, {this.isMarked = false});

  final ui.Image image;
  final FoundBoard found;

  /// Whether the user has shown where it is.
  final bool isMarked;

  late BoardDraft draft = BoardDraft.of(found);

  /// Whether the user has looked at it closely.
  bool isSeen = false;

  /// Whether this is the same board as the [other], although one of them may be a little off.
  bool covers(ScannedBoard other) =>
      image == other.image && _holdsMiddleOf(other) && other._holdsMiddleOf(this);

  bool _holdsMiddleOf(ScannedBoard other) {
    final [a, _, c, _] = other.found.corners;
    return (ui.Path()..addPolygon(found.corners, true)).contains((a + c) / 2);
  }
}
