import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/scanner/network.dart';

/// What can be on a square, in the order of the network.
const _kinds = [
  null,
  Piece.whitePawn,
  Piece.whiteKnight,
  Piece.whiteBishop,
  Piece.whiteRook,
  Piece.whiteQueen,
  Piece.whiteKing,
  Piece.blackPawn,
  Piece.blackKnight,
  Piece.blackBishop,
  Piece.blackRook,
  Piece.blackQueen,
  Piece.blackKing,
];

/// The networks are a bit too sure of what they say. Scores are divided by this, which `tool/scanner/measure.py` found.
const _doubt = 1.25;

// How much less likely something is that hardly ever happens, as a difference between scores. When the network is sure,
// there are 5.7 between that and everything else. People do get a second queen or a third knight, so these cost less.

/// How many of these a side usually has at most, and what each one more costs.
({int usual, double oneMore}) _limit(Role role) => switch (role) {
  Role.pawn => (usual: 8, oneMore: 12),
  Role.knight || Role.bishop || Role.rook => (usual: 2, oneMore: 4),
  Role.queen => (usual: 1, oneMore: 4),
  Role.king => (usual: 1, oneMore: 7),
};
const _noKing = 5.0;
const _bishopsOnSameColour = 3.0;
const _pawnAtEdge = 4.6;

/// What is on each square of a board, counted from the top left of the picture, and how sure that is from 0 to 1.
///
/// [looks] is what the network says about the same board after one or more looks from slightly different places. What is
/// something else from there is not sure, and neither is what only the rules of chess say.
List<({Piece? piece, double certainty})> understand(List<BoardScores> looks) {
  final mean = Float32List(looks.first.squares.length);
  for (final look in looks) {
    for (var i = 0; i < mean.length; i++) {
      mean[i] += look.squares[i] / looks.length;
    }
  }
  final chances = _chances(_scores(mean));
  final each = [
    for (final look in looks)
      if (_scores(look.squares) case final scores) ...[_chances(scores), _softened(scores)],
  ];
  return [
    for (var place = 0; place < 64; place++)
      if (_best(chances, place) case final kind)
        (
          piece: _kinds[kind],
          certainty:
              each.map((it) => it[place * _kinds.length + kind]).reduce((a, b) => a + b) /
              each.length,
        ),
  ];
}

/// What the network says about the [_kinds] on each square, without whether that is marked.
Float64List _scores(Float32List squares) => Float64List.fromList([
  for (var place = 0; place < 64; place++)
    for (var kind = 0; kind < _kinds.length; kind++) squares[place * 14 + kind] / _doubt,
]);

/// How likely each of the [_kinds] is on each square, with some sense for chess: pawns are never on the first and the
/// last rank, and a side has one king and no more than eight pawns, two rooks and so on. It begins with what the network
/// says, and then changes what is most unlikely until all of it fits.
Float64List _chances(Float64List said) {
  final scores = Float64List.fromList(said);
  for (final (kind, piece) in _kinds.indexed) {
    if (piece?.role != Role.pawn) continue;
    for (var i = 0; i < 8; i++) {
      scores[i * _kinds.length + kind] -= _pawnAtEdge;
      scores[(56 + i) * _kinds.length + kind] -= _pawnAtEdge;
    }
  }
  final found = [for (var place = 0; place < 64; place++) _best(scores, place)];
  var result = _afterAll(scores, found);
  // Every change makes the whole more likely, so this ends long before.
  for (var i = 0; i < 64; i++) {
    double gain(int place) {
      final start = place * _kinds.length;
      return result[start + _best(result, place)] - result[start + found[place]];
    }

    final gains = [for (var place = 0; place < 64; place++) gain(place)];
    final most = gains.reduce(math.max);
    if (most <= 0) break;
    final place = gains.indexOf(most);
    found[place] = _best(result, place);
    result = _afterAll(scores, found);
  }
  return _softened(result);
}

/// Makes chances of scores, which are 1 together on each square.
Float64List _softened(Float64List scores) {
  final result = Float64List(scores.length);
  for (var start = 0; start < result.length; start += _kinds.length) {
    final highest = scores[start + _best(scores, start ~/ _kinds.length)];
    var sum = 0.0;
    for (var i = start; i < start + _kinds.length; i++) {
      sum += result[i] = math.exp(scores[i] - highest);
    }
    for (var i = start; i < start + _kinds.length; i++) {
      result[i] /= sum;
    }
  }
  return result;
}

/// The scores of each square if all others have what was [found] there.
Float64List _afterAll(Float64List scores, List<int> found) {
  final result = Float64List.fromList(scores);
  for (final (kind, piece) in _kinds.indexed) {
    if (piece == null) continue;
    final (:usual, :oneMore) = _limit(piece.role);
    final all = [
      for (final (place, it) in found.indexed)
        if (it == kind) place,
    ];
    for (var place = 0; place < 64; place++) {
      final others = all.length - (found[place] == kind ? 1 : 0);
      var cost = others >= usual ? oneMore : 0.0;
      if (piece.role == Role.king && others == 0) cost -= _noKing;
      if (piece.role == Role.bishop && others == 1) {
        final other = all.firstWhere((it) => it != place);
        if (_isDark(other) == _isDark(place)) cost += _bishopsOnSameColour;
      }
      result[place * _kinds.length + kind] -= cost;
    }
  }
  return result;
}

bool _isDark(int place) => (place ~/ 8 + place % 8).isOdd;

/// Which of the [_kinds] has the highest number on a square.
int _best(Float64List numbers, int place) {
  final start = place * _kinds.length;
  var best = 0;
  for (var i = 1; i < _kinds.length; i++) {
    if (numbers[start + i] > numbers[start + best]) best = i;
  }
  return best;
}
