import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/foresight.dart';
import 'package:rooklab/bots/idea.dart';
import 'package:rooklab/bots/repertoire.dart';
import 'package:rooklab/bots/stage.dart';
import 'package:rooklab/maia/maia.dart';

/// How much a character likes an idea. With every point it plays such a move almost three times as often.
typedef Taste = double Function(Idea idea);

/// RookLab's own opponents. Maia tells them how likely people with a certain rating are to play each move,
/// and each has its own taste in that. So they play like people too, but like very different ones.
///
/// The names of these values are stored. Never change them.
enum Character {
  /// Brings out its queen at once.
  comet('Comet', _comet, boost: 250),

  /// Takes what it can get.
  magnet('Magnet', _magnet, boost: -100),

  /// Goes for the king, whatever it costs.
  spark('Spark', _spark, boost: 250),

  /// Castles, defends everything, and waits.
  granite('Granite', _granite),

  /// Takes away the squares of the other pieces.
  clamp('Clamp', _clamp),

  /// Exchanges what it can, and is at home in the endgame.
  frost('Frost', _frost, boost: 150),

  /// Plays what people are likely to answer wrongly.
  mirage('Mirage', _mirage, boost: -200),

  /// Copies the moves of the other side.
  echo('Echo', _echo, boost: 50);

  const Character(this.name, this.likes, {this.boost = 0});

  final String name;
  final Taste likes;

  /// How much stronger the people have to be whose moves it chooses from, to make up for its taste.
  final int boost;

  /// The openings that it knows by heart.
  Repertoire? get repertoire => _repertoires[this];

  /// Its move in the last of [positions], when it is to be about as strong as Maia with this [rating]. The
  /// positions before that are how the game got there.
  NormalMove choose(
    Maia maia,
    List<Position> positions, {
    required int rating,
    required math.Random random,
  }) {
    final position = positions.last;
    if (repertoire?.movesIn(position) case final known? when known.isNotEmpty) {
      // Now and then it feels like something else.
      if (random.nextInt(10) > 0) return known[random.nextInt(known.length)];
    }
    final chances = maia.chances(
      positions,
      rating: (rating + boost).clamp(Maia.ratings.min, Maia.ratings.max),
    );
    final before = View(position);
    final last = positions.length < 2 ? null : _lastMove(positions[positions.length - 2], position);
    final foresight = this == mirage ? Foresight(maia, positions, rating: rating) : null;
    final wanted = <NormalMove, double>{};
    for (final (index, MapEntry(key: move, value: chance)) in _likeliestFirst(chances).indexed) {
      final idea = Idea(before, move, last: last);
      var like = likes(idea);
      if (foresight != null) {
        if (index >= 6 || chance < 0.02 && index > 0) break;
        like += 1.2 * foresight.gainAfter(idea);
      }
      wanted[move] = chance * math.exp(like);
    }
    final sum = wanted.values.reduce((a, b) => a + b);
    return pickMove(wanted..updateAll((_, weight) => weight / sum), random);
  }

  static List<MapEntry<NormalMove, double>> _likeliestFirst(Map<NormalMove, double> chances) =>
      chances.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

  static NormalMove? _lastMove(Position before, Position after) => [
    for (final Candidate(:move) in candidatesIn(before))
      if (before.playUnchecked(move).board == after.board) move,
  ].firstOrNull;
}

double _comet(Idea idea) {
  if (idea.exchange == 9 || idea.offer == 9) return -2.5;
  if (idea.role != Role.queen) return 0;
  final isAtHome = idea.move.from == (idea.side == Side.white ? Square.d1 : Square.d8);
  return idea.isOpening ? (isAtHome ? 3.5 : 1.5) : 0.7;
}

double _magnet(Idea idea) => idea.taken != null
    ? 2 + 0.2 * idea.takenValue
    : 0.3 * math.min(idea.threat, 5) - 0.3 * idea.price;

double _spark(Idea idea) =>
    (idea.givesCheck ? 1.2 : 0) +
    0.4 * idea.pressure +
    (idea.pressure > 0 ? 0.5 * math.min(idea.price, 3) : 0) +
    (idea.exchange == 9 || idea.offer == 9 ? -1.5 : 0);

double _granite(Idea idea) =>
    (idea.isCastling ? 2.5 : 0) -
    0.5 * idea.price +
    (idea.exposesKing ? -1.2 : 0) +
    (idea.locks ? 0.8 : 0) -
    0.5 * (idea.after.looseOf(idea.side) - idea.before.looseOf(idea.side)) -
    (idea.role == Role.pawn && idea.taken != null ? 0.7 : 0);

double _clamp(Idea idea) =>
    0.3 * idea.restraint + (idea.locks ? 0.7 : 0) - (idea.exchange > 0 ? 1 : 0);

double _frost(Idea idea) {
  if (idea.exchange > 0) return 1.5 + 0.3 * idea.exchange;
  if (idea.offer > 0) return 0.7 + 0.25 * idea.offer;
  if (idea.before.pieces <= 4 && (idea.role == Role.king || idea.role == Role.pawn)) return 0.5;
  return idea.givesCheck && idea.taken == null ? -0.5 : 0;
}

double _mirage(Idea idea) => 0;

double _echo(Idea idea) => idea.isEcho ? 6 : 0;

/// What each character likes to begin with.
final _repertoires = {
  Character.comet: Repertoire(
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
  Character.spark: Repertoire(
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
  Character.magnet: Repertoire(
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
  Character.granite: Repertoire(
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
  Character.clamp: Repertoire(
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
  Character.frost: Repertoire(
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
  Character.mirage: Repertoire(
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
