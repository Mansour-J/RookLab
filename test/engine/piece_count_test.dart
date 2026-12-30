import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/piece_count.dart';

void main() {
  // What Stockfish 19 did when it was asked about each of these.
  const answered = {
    'the start': 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
    'one pawn has become a queen': '4k3/8/8/8/8/8/PPPPPPP1/3QKQ2 w - - 0 1',
    'two bishops on squares of one colour': 'k7/8/8/8/8/8/PPPPPPPP/1B1BK3 w - - 0 1',
    'nine queens': 'R6R/3Q4/1Q4Q1/4Q3/2Q4Q/Q4Q2/pp1Q4/kBNN1KB1 w - - 0 1',
  };
  const refused = {
    'nine white pawns': '4k3/8/8/8/8/P7/PPPPPPPP/4K3 w - - 0 1',
    'nine black pawns': '4k3/pppppppp/p7/8/8/8/8/4K3 w - - 0 1',
    'ten queens': '8/2k5/8/8/8/6KQ/Q7/QQQQQQQQ b - - 0 1',
    'a second queen beside all pawns': '4k3/8/8/8/8/8/PPPPPPPP/3QKQ2 w - - 0 1',
    'a third rook beside all pawns': 'k7/8/8/8/8/8/PPPPPPPP/R2RK2R w - - 0 1',
    'a third bishop beside all pawns': 'k7/8/8/8/8/8/PPPPPPPP/1BBBK3 w - - 0 1',
    'a third knight beside all pawns': 'k7/8/8/8/8/8/PPPPPPPP/N2NK2N w - - 0 1',
    'a queen and a rook for one pawn': 'k7/8/8/8/8/8/PPPPPPP1/RRRQKQ2 w - - 0 1',
  };
  Position read(String fen) => Chess.fromSetup(Setup.parseFen(fen), ignoreImpossibleCheck: true);

  for (final MapEntry(key: name, value: fen) in answered.entries) {
    test('$name: possible', () => expect(read(fen).hasTooManyPieces, isFalse));
  }
  for (final MapEntry(key: name, value: fen) in refused.entries) {
    test('$name: too many', () => expect(read(fen).hasTooManyPieces, isTrue));
  }
}
