import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/move_text.dart';
import 'package:rooklab/chess/premove.dart';

import '../support/chess.dart';

void main() {
  /// What [text] means as the next move of the side that is not to move in the position [fen].
  List<String> read(String text, String fen) {
    final position = positionFrom(fen);
    return [for (final move in readMove(text, position.toReadPremove(text))) move.uci];
  }

  test('a move that could be played at once is read as usual', () {
    const fen = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1';
    expect(read('Nf3', fen), ['g1f3']);
    expect(read('g1f3', fen), ['g1f3']);
    expect(read('d4', fen), ['d2d4']);
    expect(read('O-O', 'r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1'), ['e1h1']);
    // Black has the next move here.
    expect(read('Nf6', 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'), ['g8f6']);
  });

  test('a move that takes back is understood before there is something to take', () {
    const fen = 'rnbqkbnr/ppp1pppp/8/3p4/3PP3/2N5/PPP2PPP/R1BQKBNR b KQkq - 0 1';
    // Here stands a piece of its own, which is about to be taken.
    expect(read('Qxd4', fen), ['d1d4']);
    expect(read('Nxe4', fen), ['c3e4']);
    // And here nothing at all.
    expect(read('fxg3', fen), ['f2g3']);
    // A pawn that goes two squares can be taken on the one that it skips.
    expect(read('exd6', '4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1'), ['e5d6']);
  });

  test('several moves stay several, and each has a name', () {
    const fen = '4k3/8/8/3P4/8/2N1N3/8/4K3 b - - 0 1';
    final position = positionFrom(fen).toReadPremove('Nxd5');
    final moves = readMove('Nxd5', position);
    expect([for (final move in moves) position.makeSan(move).$2], ['Ncxd5', 'Nexd5']);
    expect(read('Nexd5', fen), ['e3d5']);
  });

  test('what no piece can do is no move', () {
    const fen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1';
    // Nobody takes their own king.
    for (final text in ['Nf5', 'exd5', 'Qxe1', 'hello', '']) {
      expect(read(text, fen), isEmpty, reason: text);
    }
  });

  test('a side that gives check can plan too', () {
    final position = positionFrom('4k3/8/8/8/8/8/8/K3R3 b - - 0 1');
    expect(position.isCheck, isTrue);
    expect(readMove('Rd1', position.toReadPremove('Rd1')).single, move('e1d1'));
    expect(position.toReadPremove('Rd1').turn, Side.white);
  });
}
