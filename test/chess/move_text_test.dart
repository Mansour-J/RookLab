import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/move_text.dart';

import '../support/chess.dart';

/// The moves that [text] can stand for, in standard notation.
List<String> _read(String text, String fen) {
  final position = positionFrom(fen);
  return [for (final move in readMove(text, position)) position.makeSan(move).$2];
}

const _start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

/// Knights on b1 and f3 can both go to d2, rooks on a1 and a5 both to a3. The pawns on b5 and d5 can
/// both take on c6, the latter also en passant on e6. The b-pawn and the bishop can both go to c4.
const _choices = '4k3/8/2p5/RP1Pp3/2r5/1P3N2/4B3/RN2K2R w KQ e6 0 1';

const _promotions = [Role.queen, Role.rook, Role.bishop, Role.knight];

void main() {
  test('every legal move is understood in standard notation and as two squares', () {
    var moves = 0;
    for (final fen in [
      _start,
      _choices,
      'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1',
      'r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1',
      'n1n5/PPPk4/8/8/8/8/4Kppp/5N1N b - - 0 1',
      'bqnb1rkr/pp3ppp/3ppn2/2p5/5P2/P2P4/NPP1P1PP/BQ1BNRKR w HFhf - 2 9',
      // Three queens that can go to the same square, and need both a file and a row to tell apart.
      '1k6/8/8/8/4Q2Q/8/8/K6Q w - - 0 1',
    ]) {
      final start = positionFrom(fen);
      for (final MapEntry(key: from, value: targets) in start.legalMoves.entries) {
        for (final to in targets.squares) {
          final isPromotion = start.board.pawns.has(from) && SquareSet.backranks.has(to);
          for (final piece in isPromotion ? _promotions : [null]) {
            final move = NormalMove(from: from, to: to, promotion: piece);
            final (_, san) = start.makeSan(move);
            expect(readMove(san, start), [move], reason: '$san in $fen');
            expect(readMove(move.uci, start), [move], reason: '${move.uci} in $fen');
            moves++;
          }
        }
      }
    }
    expect(moves, greaterThan(200));
  });

  group('understands', () {
    for (final (text, fen, san) in [
      ('e4', _start, 'e4'),
      ('E4', _start, 'e4'),
      ('  Nf3 ', _start, 'Nf3'),
      ('nf3', _start, 'Nf3'),
      ('Ngf3', _start, 'Nf3'),
      ('N1f3', _start, 'Nf3'),
      ('Ng1-f3', _start, 'Nf3'),
      ('Ng1–f3', _start, 'Nf3'),
      ('g1f3', _start, 'Nf3'),
      ('e2-e4', _start, 'e4'),
      ('1. e4', _start, 'e4'),
      ('1.e4', _start, 'e4'),
      ('1 e4', _start, 'e4'),
      ('1... e4', _start, 'e4'),
      ('12… Nf3!?', _start, 'Nf3'),
      ('Nf3.', _start, 'Nf3'),
      ('Nbd2', _choices, 'Nbd2'),
      ('nfd2', _choices, 'Nfd2'),
      ('N3d2', _choices, 'Nfd2'),
      ('R5a3', _choices, 'R5a3'),
      ('bxc4', _choices, 'bxc4'),
      ('b:c4', _choices, 'bxc4'),
      ('bc4', _choices, 'bxc4'),
      ('Bc4', _choices, 'Bxc4'),
      ('dc6', _choices, 'dxc6'),
      ('dxe6 e.p.', _choices, 'dxe6'),
      ('dxe6ep', _choices, 'dxe6'),
      ('O-O', _choices, 'O-O'),
      ('0-0', _choices, 'O-O'),
      ('o-o', _choices, 'O-O'),
      ('oo', _choices, 'O-O'),
      ('00', _choices, 'O-O'),
      ('O—O', _choices, 'O-O'),
      ('e1g1', _choices, 'O-O'),
      ('e1h1', _choices, 'O-O'),
      ('0-0', 'r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1', 'O-O'),
      ('0-0-0', 'r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1', 'O-O-O'),
      ('e8c8', 'r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1', 'O-O-O'),
      ('a8=Q', '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a8=Q'),
      ('a8q', '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a8=Q'),
      ('a8(N)', '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a8=N'),
      ('axb8=R+', '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'axb8=R+'),
      ('ab8r', '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'axb8=R+'),
      ('a7a8b', '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a8=B'),
    ]) {
      test('"$text" as $san', () => expect(_read(text, fen), [san]));
    }
  });

  group('gives a choice', () {
    test('when two pieces can go there', () {
      expect(_read('Nd2', _choices), unorderedEquals(['Nbd2', 'Nfd2']));
      expect(_read('Ra3', _choices), unorderedEquals(['R1a3', 'R5a3']));
    });

    test('when a pawn can become several pieces', () {
      expect(_read('a8', '4k3/P7/8/8/8/8/8/4K3 w - - 0 1'), ['a8=Q+', 'a8=R+', 'a8=B', 'a8=N']);
    });
  });

  test('a king next to where it lands when castling can still make the ordinary move', () {
    // Chess960, with the king on f1 and the rook on h1.
    const fen = '4k3/8/8/8/8/8/8/5K1R w H - 0 1';
    expect(_read('f1g1', fen), ['Kg1']);
    expect(_read('f1h1', fen), ['O-O']);
    expect(_read('O-O', fen), ['O-O']);
  });

  test('refuses everything else', () {
    for (final text in ['', '  ', 'e5', 'Nf6', 'Ne4', '+', '1.', '--', 'O-O', 'king', 'e4 e5']) {
      expect(_read(text, _start), isEmpty, reason: '"$text"');
    }
    expect(_read('Nf3 e5', '4k3/8/8/4p3/8/5N2/8/4K3 w - - 0 1'), isEmpty, reason: 'two moves');
    expect(_read('c6', _choices), isEmpty, reason: 'a capture needs the file of the pawn');
  });
}
