import 'package:dartchess/dartchess.dart';

/// A number for a position, by which it can be found again. Positions count as the same if the pieces, the side to move
/// and the rights to castle and to capture en passant are, however they were reached.
///
/// Two positions with the same number by chance are possible, but with 64 bits nobody will ever have so many.
int positionKey(Position position) {
  final fen = position.fen;
  // FNV-1a, which needs no table and is the same on every device.
  var key = 0xcbf29ce484222325;
  var spaces = 0;
  for (var i = 0; i < fen.length; i++) {
    final unit = fen.codeUnitAt(i);
    // What follows the fourth field counts moves.
    if (unit == 0x20 && ++spaces == 4) break;
    key = (key ^ unit) * 0x100000001b3;
  }
  return key;
}

/// A move as a number that is small in a database.
int writeMove(NormalMove move) =>
    move.from | move.to << 6 | (move.promotion == null ? 0 : move.promotion!.index + 1) << 12;

NormalMove readMove(int number) => NormalMove(
  from: Square(number & 63),
  to: Square(number >> 6 & 63),
  promotion: number >> 12 == 0 ? null : Role.values[(number >> 12) - 1],
);
