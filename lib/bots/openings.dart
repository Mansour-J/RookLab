import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/bot.dart';

/// Lines in standard algebraic notation that somebody likes to play.
typedef Repertoire = ({List<String> asWhite, List<String> asBlack});

/// The moves with which [repertoire] goes on from [position], whichever way that was reached. A move is there
/// once for each line that has it, so that one with more to it is also played more often.
List<NormalMove> movesFrom(Position position, Repertoire repertoire) => [
  for (final line in position.turn == Side.white ? repertoire.asWhite : repertoire.asBlack)
    ?_nextIn(line, position),
];

NormalMove? _nextIn(String line, Position position) {
  Position reached = Chess.initial;
  for (final san in line.split(' ')) {
    final move = reached.parseSan(san)! as NormalMove;
    if (reached.turn == position.turn && reached.board == position.board) {
      return position.isLegal(move) ? move : null;
    }
    reached = reached.playUnchecked(move);
  }
  return null;
}

/// The openings of those who have favourites.
const openings = <Character, Repertoire>{
  Character.comet: (
    asWhite: [
      'e4 e5 Qh5 Nc6 Bc4 g6 Qf3',
      'e4 e5 Bc4 Nc6 Qh5',
      'e4 e5 Bc4 Nf6 Qf3',
      'e4 e5 Bc4 Bc5 Qh5',
      'e4 c5 Bc4 Nc6 Qf3',
      'e4 c5 Bc4 e6 Qe2',
      'e4 e6 d4 d5 exd5 exd5 Qe2+',
      'e4 e6 Bc4 d5 exd5 exd5 Qe2+',
      'e4 c6 Bc4 d5 exd5 cxd5 Bb5+ Nc6 Qf3',
      'e4 d5 exd5 Qxd5 Qf3',
      'e4 d6 Bc4 Nf6 Qf3',
      'e4 g6 Bc4 Bg7 Qf3',
    ],
    asBlack: [
      'e4 d5 exd5 Qxd5 Nc3 Qa5',
      'e4 e5 Nf3 Qf6',
      'e4 e5 Nc3 Qg5',
      'e4 e5 Bc4 Qf6',
      'e4 e5 d4 exd4 Qxd4 Qf6',
      'e4 e5 f4 Qh4+',
      'd4 c5 dxc5 Qa5+',
      'd4 c5 d5 Qa5+',
      'd4 c5 c3 cxd4 cxd4 Qb6',
      'd4 c5 e3 Qb6',
      'd4 c5 Nf3 Qa5+',
      'c4 e5 Nc3 Qh4',
      'Nf3 c5 e4 Qa5',
    ],
  ),
  Character.spark: (
    asWhite: [
      'e4 e5 f4 exf4 Nf3 g5 h4 g4 Ne5',
      'e4 e5 f4 exf4 Bc4',
      'e4 e5 f4 d5 exd5',
      'e4 e5 d4 exd4 c3 dxc3 Bc4 cxb2 Bxb2',
      'e4 e5 Nf3 Nc6 Bc4 Bc5 b4 Bxb4 c3',
      'e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5 Nxd5 Nxf7',
      'e4 c5 d4 cxd4 c3 dxc3 Nxc3',
      'e4 c5 b4 cxb4 a3',
      'e4 e6 d4 d5 e5 c5 c3 Nc6 Nf3 Qb6 Bd3',
      'e4 e6 d4 d5 Nc3 dxe4 f3',
      'e4 c6 d4 d5 f3 dxe4 Nc3',
      'e4 d5 d4 dxe4 Nc3 Nf6 f3 exf3 Nxf3',
      'e4 d6 d4 Nf6 Nc3 g6 f4',
      'e4 g6 d4 Bg7 Nc3 d6 f4',
      'e4 Nf6 e5 Nd5 c4 Nb6 d4 d6 f4',
    ],
    asBlack: [
      'e4 e5 Nf3 f5',
      'e4 e5 Nf3 d5 exd5 e4',
      'e4 e5 Nf3 Nc6 Bb5 f5',
      'e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 Bc5',
      'e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Qh4',
      'e4 e5 Nc3 Nf6 f4 d5',
      'e4 e5 Bc4 Nf6 d4 exd4 Nf3 Nxe4',
      'e4 e5 f4 d5 exd5 e4',
      'd4 Nf6 c4 e5 dxe5 Ng4',
      'd4 Nf6 c4 c5 d5 b5 cxb5 a6',
      'd4 d5 c4 e5 dxe5 d4',
      'd4 d5 Nc3 e5',
      'c4 e5 Nc3 f5',
      'Nf3 f5 e4 fxe4 Ng5 Nf6 d3 e5',
      'Nf3 d5 g3 e5',
    ],
  ),
  Character.magnet: (
    asWhite: [
      'd4 e5 dxe5 Nc6 Nf3 Qe7 Qd5',
      'd4 Nf6 c4 e5 dxe5 Ng4 Nf3',
      'd4 Nf6 c4 c5 d5 b5 cxb5 a6 bxa6',
      'd4 d5 c4 e5 dxe5',
      'e4 d5 exd5 Nf6 c4 c6 dxc6',
      'e4 e5 Nf3 d5 Nxe5',
      'e4 e5 Nf3 f5 Nxe5',
      'e4 e5 Nf3 Nf6 Nxe5',
    ],
    asBlack: [
      'e4 e5 f4 exf4 Nf3 g5',
      'e4 e5 d4 exd4 c3 dxc3 Bc4 cxb2 Bxb2',
      'e4 e5 Nf3 Nc6 Bc4 Bc5 b4 Bxb4',
      'e4 c5 d4 cxd4 c3 dxc3 Nxc3',
      'e4 c5 b4 cxb4',
      'e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 Bg5 e6 f4 Qb6 Qd2 Qxb2',
      'e4 d5 d4 dxe4 Nc3 Nf6 f3 exf3',
      'd4 d5 c4 dxc4 e3 b5',
      'd4 d5 c4 dxc4 e4 b5',
      'd4 d5 c4 dxc4 Nf3 c6',
      'd4 d5 e4 dxe4 Nc3 Nf6 f3 exf3',
      'd4 d5 Bf4 c5 e3 Qb6 Nc3 Qxb2',
      'd4 Nf6 Bg5 Ne4 Bf4 c5 d5 Qb6 Nd2 Qxb2',
    ],
  ),
  Character.granite: (
    asWhite: [
      'd4 d5 Bf4 Nf6 e3 e6 Nf3 Bd6 Bg3 O-O Bd3 c5 c3 Nc6 Nbd2',
      'd4 d5 Bf4 c5 e3 Nc6 c3 Nf6 Nd2 e6 Ngf3',
      'd4 d5 Bf4 Bf5 e3 e6 Nf3',
      'd4 Nf6 Bf4 g6 e3 Bg7 Nf3 O-O Be2 d6 h3 Nbd7 O-O',
      'd4 Nf6 Bf4 e6 e3 c5 c3 Nc6 Nd2 d5 Ngf3',
      'd4 e6 Bf4 d5 e3',
      'd4 g6 Bf4 Bg7 e3 d6 Nf3',
      'd4 d6 Bf4',
      'd4 f5 Bf4 Nf6 e3 e6 Nf3',
      'd4 c5 c3',
    ],
    asBlack: [
      'e4 e6 d4 d5 e5 c5 c3 Nc6 Nf3',
      'e4 e6 d4 d5 Nc3 Nf6 Bg5 Be7',
      'e4 e6 d4 d5 Nd2 Nf6',
      'e4 e6 d4 d5 exd5 exd5 Nf3 Nf6 Bd3 Bd6 O-O O-O',
      'e4 e6 Nf3 d5',
      'd4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3 h6',
      'd4 d5 c4 e6 Nf3 Nf6 g3 Be7 Bg2 O-O',
      'd4 d5 Nf3 Nf6 Bf4 e6 e3 Bd6',
      'd4 d5 Bf4 Nf6 e3 e6',
      'c4 e6 Nc3 d5',
      'Nf3 d5 g3 Nf6 Bg2 e6 O-O Be7',
    ],
  ),
  Character.clamp: (
    asWhite: [
      'e4 e6 d4 d5 e5 c5 c3',
      'e4 c6 d4 d5 e5 Bf5 Nf3',
      'e4 c5 Nf3 Nc6 d4 cxd4 Nxd4 g6 c4',
      'e4 c5 Nf3 d6 Bb5+ Bd7 Bxd7+ Qxd7 c4',
      'e4 c5 c4',
      'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O h3',
      'e4 Nf6 e5 Nd5 d4 d6 c4 Nb6 f4',
      'e4 d6 d4 Nf6 Nc3 g6 f4 Bg7 Nf3',
      'e4 g6 d4 Bg7 c4 d6 Nc3',
    ],
    asBlack: [
      'd4 f5 c4 Nf6 g3 e6 Bg2 d5 Nf3 c6',
      'd4 f5 Nf3 Nf6 g3 e6 Bg2 d5',
      'e4 e6 d4 d5 e5 c5 c3 Nc6 Nf3 Bd7',
      'e4 e6 d4 d5 Nc3 Bb4 e5 c5',
      'c4 f5 Nc3 Nf6 g3 e6',
      'Nf3 f5 g3 Nf6 Bg2 e6',
    ],
  ),
  Character.frost: (
    asWhite: [
      'e4 e5 Nf3 Nc6 Bb5 a6 Bxc6 dxc6 d4 exd4 Qxd4 Qxd4 Nxd4',
      'e4 e5 Nf3 Nc6 Bb5 Nf6 Bxc6 dxc6',
      'e4 e5 Nf3 Nc6 Bb5 d6 Bxc6+ bxc6 d4',
      'e4 e5 Nf3 d6 d4 exd4 Qxd4',
      'e4 e5 Nf3 Nf6 Nxe5 d6 Nf3 Nxe4 Qe2 Qe7 d3 Nf6 Bg5',
      'e4 c5 Nf3 Nc6 Bb5 g6 Bxc6',
      'e4 c5 Nf3 d6 Bb5+ Bd7 Bxd7+',
      'e4 c5 Nf3 d6 Bb5+ Nc6 Bxc6+ bxc6',
      'e4 e6 d4 d5 exd5 exd5 Bd3 Bd6 Qe2+',
      'e4 c6 d4 d5 exd5 cxd5 Bd3 Nc6 c3 Nf6 Bf4',
      'e4 d6 d4 Nf6 Nc3 e5 dxe5 dxe5 Qxd8+ Kxd8',
      'e4 d5 exd5 Qxd5 Nf3',
    ],
    asBlack: [
      'e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Nxe4 d4 Nd6 Bxc6 dxc6 dxe5 Nf5 Qxd8+ Kxd8',
      'e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Nf6 Nxc6 bxc6 e5 Qe7 Qe2',
      'e4 e5 Nf3 Nc6 Bc4 Nf6 d3 Be7',
      'e4 e5 Nc3 Nf6 Bc4 Nxe4 Nxe4 d5',
      'e4 e5 d4 exd4 Qxd4 Nc6',
      'd4 d5 c4 c6 cxd5 cxd5 Nc3 Nf6 Bf4 Nc6 e3 Bf5',
      'd4 d5 c4 dxc4 Nf3 Nf6 e3 e6 Bxc4 c5 dxc5 Qxd1+',
      'd4 d5 Bf4 c5 e3 Nc6 c3 Qb6 Qb3 c4',
      'c4 c5 Nc3 Nc6 Nf3 Nf6 d4 cxd4 Nxd4 Nxd4 Qxd4',
      'Nf3 d5 d4 Nf6 c4 dxc4',
    ],
  ),
  Character.mirage: (
    asWhite: [
      'e4 e5 Nf3 d6 Bc4 Bg4 Nc3',
      'e4 e5 Nc3 Nf6 Bc4 Nxe4 Qh5',
      'e4 e5 Nf3 Nf6 Nxe5 Nxe4 Qe2',
      'e4 c6 d4 d5 Nc3 dxe4 Nxe4 Nd7 Qe2',
      'e4 c5 d4 cxd4 c3 dxc3 Nxc3 Nc6 Nf3 d6 Bc4 Nf6 e5',
      'e4 e6 d4 d5 e5 c5 c3 Nc6 Nf3 Qb6 Bd3',
      'e4 d5 exd5 Qxd5 Nc3 Qa5 d4 Nf6 Bd2',
    ],
    asBlack: [
      'e4 e5 Nf3 Nc6 Bc4 Nd4',
      'e4 e5 Nf3 Nf6 Nxe5 Nc6 Nxc6 dxc6',
      'e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Ng4 h3 h5',
      'e4 e5 Bc4 Nf6 d3 c6 Nf3 d5',
      'd4 e5 dxe5 Nc6 Nf3 Qe7 Bf4 Qb4+',
      'd4 Nf6 c4 e5 dxe5 Ng4 Bf4 Nc6 Nf3 Bb4+ Nbd2 Qe7',
      'd4 d5 c4 e6 Nc3 Nf6 Bg5 Nbd7',
      'd4 d5 c4 e5 dxe5 d4 e3 Bb4+',
      'c4 e5 Nc3 Nf6 g3 c6 Bg2 d5',
      'Nf3 d5 g3 Bg4 Bg2 Nd7',
    ],
  ),
};
