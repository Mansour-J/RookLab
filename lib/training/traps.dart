import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/openings.dart';

/// A line in which a natural move loses at once. The user plays the side that sets the trap.
///
/// The names of these values are stored. Never change them.
enum Trap {
  legal(
    'Légal’s Mate',
    Side.white,
    'e4 e5 Nf3 d6 Bc4 Bg4 Nc3 g6 Nxe5 Bxd1 Bxf7+ Ke7 Nd5#',
    mistake: 10,
    opening: 'Philidor Defence',
  ),
  friedLiver(
    'Fried Liver Attack',
    Side.white,
    'e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5 Nxd5 Nxf7 Kxf7 Qf3+ Ke6 Nc3',
    mistake: 10,
    opening: 'Two Knights Defence',
  ),
  petrov(
    'Petrov: the hasty knight',
    Side.white,
    'e4 e5 Nf3 Nf6 Nxe5 Nxe4 Qe2 Nf6 Nc6+',
    mistake: 8,
  ),
  damiano(
    'Damiano Defence',
    Side.white,
    'e4 e5 Nf3 f6 Nxe5 fxe5 Qh5+ Ke7 Qxe5+ Kf7 Bc4+',
    mistake: 6,
  ),
  philidor(
    'Philidor: the open diagonal',
    Side.white,
    'e4 e5 Nf3 d6 d4 Nd7 Bc4 Be7 dxe5 dxe5 Qd5 Nh6 Bxh6',
    mistake: 10,
  ),
  caroKann(
    'Caro-Kann: smothered',
    Side.white,
    'e4 c6 d4 d5 Nc3 dxe4 Nxe4 Nd7 Qe2 Ngf6 Nd6#',
    mistake: 10,
  ),
  magnusSmith(
    'Magnus Smith Trap',
    Side.white,
    'e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 Nc6 Bc4 g6 Nxc6 bxc6 e5 dxe5 Bxf7+',
    mistake: 16,
    opening: 'Sicilian Defence',
  ),
  frenchAdvance(
    'French: the greedy queen',
    Side.white,
    'e4 e6 d4 d5 e5 c5 c3 Nc6 Nf3 Qb6 Bd3 cxd4 cxd4 Nxd4 Nxd4 Qxd4 Bb5+',
    mistake: 16,
  ),
  greco(
    'Greco’s Mate',
    Side.white,
    'e4 b6 d4 Bb7 Bd3 f5 exf5 Bxg2 Qh5+ g6 fxg6 Nf6 gxh7+ Nxh5 Bg6#',
    mistake: 12,
    opening: 'Owen Defence',
  ),
  dutch(
    'Dutch: the caught bishop',
    Side.white,
    'd4 f5 Bg5 h6 Bh4 g5 Bg3 f4 e3 h5 Bd3 Rh6 Qxh5+ Rxh5 Bg6#',
    mistake: 12,
  ),
  acceptedGambit(
    'Queen’s Gambit Accepted: the pawn that stays',
    Side.white,
    'd4 d5 c4 dxc4 e3 b5 a4 c6 axb5 cxb5 Qf3',
    mistake: 10,
  ),
  blackburne(
    'Blackburne Shilling Gambit',
    Side.black,
    'e4 e5 Nf3 Nc6 Bc4 Nd4 Nxe5 Qg5 Nxf7 Qxg2 Rf1 Qxe4+ Be2 Nf3#',
    mistake: 9,
    opening: 'Italian Game',
  ),
  noahsArk(
    'Noah’s Ark Trap',
    Side.black,
    'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 d6 d4 b5 Bb3 Nxd4 Nxd4 exd4 Qxd4 c5 Qd5 Be6 Qc6+ Bd7 Qd5 c4',
    mistake: 15,
    opening: 'Ruy Lopez',
  ),
  mortimer(
    'Mortimer Trap',
    Side.black,
    'e4 e5 Nf3 Nc6 Bb5 Nf6 d3 Ne7 Nxe5 c6 Ba4 Qa5+ Nc3 Qxe5',
    mistake: 11,
    opening: 'Ruy Lopez',
  ),
  fishingPole(
    'Fishing Pole Trap',
    Side.black,
    'e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Ng4 h3 h5 hxg4 hxg4 Ne1 Qh4 f3 g3',
    mistake: 11,
    opening: 'Ruy Lopez',
  ),
  stafford(
    'Stafford Gambit',
    Side.black,
    'e4 e5 Nf3 Nf6 Nxe5 Nc6 Nxc6 dxc6 d3 Bc5 Bg5 Nxe4 Bxd8 Bxf2+ Ke2 Bg4#',
    mistake: 13,
    opening: 'Petrov’s Defence',
  ),
  kingsGambit(
    'King’s Gambit: the open king',
    Side.black,
    'e4 e5 f4 Bc5 fxe5 Qh4+ g3 Qxe4+ Qe2 Qxh1',
    mistake: 5,
  ),
  siberian(
    'Siberian Trap',
    Side.black,
    'e4 c5 d4 cxd4 c3 dxc3 Nxc3 Nc6 Nf3 e6 Bc4 Qc7 O-O Nf6 Qe2 Ng4 h3 Nd4',
    mistake: 17,
    opening: 'Smith-Morra Gambit',
  ),
  lasker(
    'Lasker Trap',
    Side.black,
    'd4 d5 c4 e5 dxe5 d4 e3 Bb4+ Bd2 dxe3 Bxb4 exf2+ Ke2 fxg1=N+',
    mistake: 11,
    opening: 'Albin Countergambit',
  ),
  elephant(
    'Elephant Trap',
    Side.black,
    'd4 d5 c4 e6 Nc3 Nf6 Bg5 Nbd7 cxd5 exd5 Nxd5 Nxd5 Bxd8 Bb4+',
    mistake: 11,
    opening: 'Queen’s Gambit Declined',
  ),
  kieninger(
    'Kieninger Trap',
    Side.black,
    'd4 Nf6 c4 e5 dxe5 Ng4 Bf4 Nc6 Nf3 Bb4+ Nbd2 Qe7 a3 Ngxe5 axb4 Nd3#',
    mistake: 15,
    opening: 'Budapest Gambit',
  ),
  englund(
    'Englund Gambit',
    Side.black,
    'd4 e5 dxe5 Nc6 Nf3 Qe7 Bf4 Qb4+ Bd2 Qxb2 Bc3 Bb4 Qd2 Bxc3 Qxc3 Qc1#',
    mistake: 11,
  );

  const Trap(this.title, this.side, this.moves, {required this.mistake, this.opening});

  /// Names of openings are the same in most languages, so this is not among the translated texts.
  final String title;

  /// The opening that it belongs to. Null if the [title] says it already.
  final String? opening;

  final Side side;

  /// In standard algebraic notation, separated by spaces.
  final String moves;

  /// Which of the [moves] is the one that loses, counted from 1.
  final int mistake;

  Game get game => Opening.gameOf(moves);

  Exercise start() => Exercise(
    Chess.initial,
    line: game.moves.map((node) => node.move).toList(),
    side: side,
    acceptsAnyMate: true,
  );
}
