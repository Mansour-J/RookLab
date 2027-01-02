import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';

/// Moves with pictures of the pieces instead of letters, which are the same in every language.
extension Figurines on MoveNode {
  /// Such as `♞xe5+`.
  String get figurine => san.withFigurines;

  /// Such as `12… ♞xe5+`.
  String get numberedFigurine => numbered.withFigurines;
}

/// For a move that has no name yet, because the position in which it will be played is not known.
extension PlannedFigurines on NormalMove {
  /// Such as `♞g1–f3`. The piece is where it is in [position].
  String figurineIn(Position position) {
    final squares = '${from.name}–${to.name}';
    return switch (position.board.roleAt(from)!) {
      Role.pawn => squares,
      final role => '${role.uppercaseLetter}$squares'.withFigurines,
    };
  }
}

/// For moves in standard algebraic notation that are only there as text.
extension TextFigurines on String {
  /// The solid pieces, for both sides: the outlined ones are hard to tell apart when they are small.
  static const _figurines = {'K': '♚', 'Q': '♛', 'R': '♜', 'B': '♝', 'N': '♞'};

  /// Only the pieces are capitals. Castling is written with an O.
  String get withFigurines => replaceAllMapped(RegExp('[KQRBN]'), (match) => _figurines[match[0]]!);
}
