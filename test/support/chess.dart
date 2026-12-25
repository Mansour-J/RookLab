import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_line.dart';

final throwsIllegal = throwsA(isA<PlayException>());

Move move(String uci) => Move.parse(uci)!;

Position positionFrom(String fen) => Chess.fromSetup(Setup.parseFen(fen));

GameLine lineFrom(String fen, [List<String> moves = const []]) =>
    GameLine(positionFrom(fen)).playAll(moves);

extension PlayAll on GameLine {
  GameLine playAll(Iterable<String> uciMoves) =>
      uciMoves.fold(this, (line, uci) => line.play(move(uci)));
}

/// Four moves after which the starting position is on the board again.
const knightsOutAndBack = ['g1f3', 'g8f6', 'f3g1', 'f6g8'];
