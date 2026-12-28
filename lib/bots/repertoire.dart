import 'package:dartchess/dartchess.dart';

/// The openings that a character knows by heart.
final class Repertoire {
  /// Each line is in standard algebraic notation, separated by spaces.
  Repertoire({required List<String> asWhite, required List<String> asBlack}) {
    for (final line in asWhite) {
      _add(line, Side.white);
    }
    for (final line in asBlack) {
      _add(line, Side.black);
    }
  }

  /// The moves for each position, whichever way it was reached. A move is there once for each line that
  /// goes on with it, and so is played more often if there is much to say about it.
  final _moves = <Board, List<NormalMove>>{};

  void _add(String line, Side side) {
    Position position = Chess.initial;
    for (final san in line.split(' ')) {
      final move = position.parseSan(san);
      if (move is! NormalMove) throw FormatException('$san is not legal', line);
      if (position.turn == side) (_moves[position.board] ??= []).add(move);
      position = position.playUnchecked(move);
    }
  }

  List<NormalMove> movesIn(Position position) => [
    for (final move in _moves[position.board] ?? const <NormalMove>[])
      if (position.isLegal(move)) move,
  ];
}
