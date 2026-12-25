import 'package:rooklab/chess/game.dart';

/// Moves with pictures of the pieces instead of letters, which are the same in every language.
extension Figurines on MoveNode {
  /// Such as `♞xe5+`.
  String get figurine => san.withFigurines;

  /// Such as `12… ♞xe5+`.
  String get numberedFigurine => numbered.withFigurines;
}

extension on String {
  /// The solid pieces, for both sides: the outlined ones are hard to tell apart when they are small.
  static const _figurines = {'K': '♚', 'Q': '♛', 'R': '♜', 'B': '♝', 'N': '♞'};

  /// Only the pieces are capitals. Castling is written with an O.
  String get withFigurines => replaceAllMapped(RegExp('[KQRBN]'), (match) => _figurines[match[0]]!);
}
