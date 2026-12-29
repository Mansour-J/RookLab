import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';

final throwsIllegal = throwsA(isA<PlayException>());

Move move(String uci) => Move.parse(uci)!;

Position positionFrom(String fen) => Chess.fromSetup(Setup.parseFen(fen));

/// A game that starts with the position [fen], opened after [moves].
Game gameFrom(String fen, [List<String> moves = const []]) =>
    Game(positionFrom(fen)).playAll(moves);

extension PlayAll on Game {
  Game playAll(Iterable<String> uciMoves) =>
      uciMoves.fold(this, (game, uci) => game.play(move(uci)));

  /// The moves that led to the current position, such as `e4 e5 Nf3`.
  String get line => moves.map((move) => move.san).join(' ');

  /// All moves of the game, with variations in brackets after the move they replace, such as
  /// `e4 (d4 d5) e5`.
  String get tree => _treeAfter(start);
}

String _treeAfter(GameNode node) => switch (node.children) {
  [] => '',
  [final next, ...final variations] => [
    next.san,
    for (final variation in variations) '(${'${variation.san} ${_treeAfter(variation)}'.trim()})',
    _treeAfter(next),
  ].join(' ').trim(),
};

/// Four moves after which the starting position is on the board again.
const knightsOutAndBack = ['g1f3', 'g8f6', 'f3g1', 'f6g8'];

/// The same when Black begins.
const knightsBackAndOut = ['g8f6', 'g1f3', 'f6g8', 'f3g1'];
