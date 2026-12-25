import 'package:dartchess/dartchess.dart';

/// The legal moves in [position] that [text] can stand for: one if it is clear, several if it is not,
/// and none if there is no such move.
///
/// Understands the ways in which people type moves and programs write them, besides standard
/// algebraic notation. `Nf3` can also be `nf3`, `Ngf3`, `Ng1-f3` or `g1f3`, `exd5` can be `ed5`,
/// `e8=Q` can be `e8q` and `O-O` can be `0-0`. Skips a move number in front, and signs such as `+` and
/// `!?`.
List<NormalMove> readMove(String text, Position position) {
  final typed = _simplify(text);
  if (typed.isEmpty) return const [];

  // Every spelling names the square that the move leads to, except for castling, where that is the
  // square of the rook. To compare only those moves is what makes it fast to read a file of games.
  final typedInLowerCase = typed.toLowerCase();
  final targets = position.board
      .bySide(position.turn)
      .union(
        SquareSet.fromSquares([
          for (final square in _square.allMatches(typedInLowerCase)) Square.fromName(square[0]!),
        ]),
      );

  final exact = <NormalMove>[];
  final otherCase = <NormalMove>[];
  for (final move in _legalMoves(position, targets)) {
    final spellings = _spellings(move, position);
    if (spellings.contains(typed)) {
      exact.add(move);
    } else if (spellings.any((spelling) => spelling.toLowerCase() == typedInLowerCase)) {
      otherCase.add(move);
    }
  }
  // So `bc4` is a capture by the b-pawn if that is possible, and only otherwise a bishop move.
  return exact.isNotEmpty ? exact : otherCase;
}

final _square = RegExp('[a-h][1-8]');
final _number = RegExp(r'^[1-9]\d*(?:\s*[.…]+|\s)\s*');
final _enPassant = RegExp(r'\s*e\.?p\.?$');

/// Signs that do not help to tell moves apart. The dashes include those that phones like to insert.
final _signs = RegExp(r'[.x:×\-\u2010-\u2015\u2212=+#!?()/]');

String _simplify(String text) => text
    .trim()
    .replaceFirst(_number, '')
    .replaceFirst(_enPassant, '')
    .replaceAll(_signs, '')
    // Castling with zeros. There are no others: rows are numbered from 1.
    .replaceAll('0', 'O');

/// Only those that lead to [targets].
Iterable<NormalMove> _legalMoves(Position position, SquareSet targets) sync* {
  for (final MapEntry(key: from, value: legal) in position.legalMoves.entries) {
    final isPawn = position.board.pawns.has(from);
    for (final to in legal.intersect(targets).squares) {
      if (isPawn && SquareSet.backranks.has(to)) {
        for (final role in const [Role.queen, Role.rook, Role.bishop, Role.knight]) {
          yield NormalMove(from: from, to: to, promotion: role);
        }
      } else {
        yield NormalMove(from: from, to: to);
      }
    }
  }
}

/// How [move] can be written, after [_simplify].
List<String> _spellings(NormalMove move, Position position) {
  final NormalMove(:from, :to, :promotion) = move;
  final role = position.board.roleAt(from)!;
  final squares = '${from.name}${to.name}';

  switch (role) {
    // Castling, which dartchess has as the king taking its own rook.
    case Role.king when position.board.bySide(position.turn).has(to):
      final isKingside = to > from;
      final target = Square.fromCoords(isKingside ? File.g : File.c, from.rank);
      return [
        isKingside ? 'OO' : 'OOO',
        squares,
        // In Chess960 the king can start next to its target, and then this is an ordinary move.
        if ((target.file - from.file).abs() > 1) '${from.name}${target.name}',
      ];
    case Role.pawn:
      return [
        for (final way in [
          if (from.file == to.file) to.name else '${from.file.name}${to.name}',
          squares,
        ]) ...[way, if (promotion != null) '$way${promotion.uppercaseLetter}'],
      ];
    default:
      return [
        squares,
        for (final origin in ['', from.file.name, from.rank.name, from.name])
          '${role.uppercaseLetter}$origin${to.name}',
      ];
  }
}
