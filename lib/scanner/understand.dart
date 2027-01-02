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

/// How much alike two squares must be to count, and how much the others count at most.
const _alike = 12.0;
const _others = 0.8;

/// What is on a square, and how sure that is from 0 to 1.
typedef Understood = ({Piece? piece, double certainty});

/// What is on each square of the boards of a picture, counted from the top left of each.
///
/// For each board, there is what the network says after one or more looks from slightly different places. What is
/// something else from there is not sure, and neither is what only the rules of chess or other squares say.
List<List<Understood>> understand(List<List<BoardScores>> boards) => [
  for (final (index, scores) in _compared(boards).indexed) _understood(boards[index], scores),
];

List<Understood> _understood(List<BoardScores> looks, Float64List scores) {
  final chances = _chances(scores);
  final each = [
    for (final look in looks)
      if (_scores([look]) case final scores) ...[_chances(scores), _softened(scores)],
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

/// What the network says about the [_kinds] on each square, without whether that is marked. It is the mean of all looks.
Float64List _scores(List<BoardScores> looks) => Float64List.fromList([
  for (var place = 0; place < 64; place++)
    for (var kind = 0; kind < _kinds.length; kind++)
      looks.map((it) => it.squares[place * 14 + kind]).reduce((a, b) => a + b) /
          (looks.length * _doubt),
]);

/// The scores of each board after all squares that look alike have been compared. All boards of a picture have the same
/// pieces, so what nobody could say of one of them may be clear from the others.
List<Float64List> _compared(List<List<BoardScores>> boards) {
  final result = [for (final looks in boards) _scores(looks)];
  final squares = [
    for (final (board, looks) in boards.indexed)
      for (var place = 0; place < 64; place++)
        if (_Square(board, place, looks) case final square when square.taken > 0.01) square,
  ];
  final taken = squares.fold(0.0, (sum, it) => sum + it.taken);
  if (squares.isEmpty) return result;
  final depth = squares.first.shape.length;
  final mean = Float32x4List(depth);
  for (final it in squares) {
    for (var i = 0; i < depth; i++) {
      mean[i] += it.shape[i].scale(it.taken / taken);
    }
  }
  for (final it in squares) {
    it.turnFrom(mean);
  }
  for (final square in squares) {
    final said = Float64List(_kinds.length);
    var total = 0.0;
    for (final other in squares) {
      if (identical(other, square)) continue;
      final weight = other.taken * math.exp(_alike * (square.likeness(other) - 1));
      total += weight;
      for (var kind = 0; kind < said.length; kind++) {
        said[kind] += weight * other.said[kind];
      }
    }
    final part = _others * square.taken * total / (total + 0.5);
    for (var kind = 0; kind < said.length; kind++) {
      result[square.board][square.place * _kinds.length + kind] =
          (square.said[kind] * (1 - part) + said[kind] / math.max(total, 1e-9) * part) / _doubt;
    }
  }
  return result;
}

/// A square that is compared with others.
final class _Square {
  _Square(this.board, this.place, List<BoardScores> looks)
    : shape = looks.first.shapes.sublist(
        place * (looks.first.shapes.length ~/ 64),
        (place + 1) * (looks.first.shapes.length ~/ 64),
      ) {
    for (var kind = 0; kind < said.length; kind++) {
      said[kind] =
          looks.map((it) => it.squares[place * 14 + kind]).reduce((a, b) => a + b) / looks.length;
    }
    final highest = said.reduce(math.max);
    final sum = said.map((it) => math.exp(it - highest)).reduce((a, b) => a + b);
    for (var kind = 0; kind < said.length; kind++) {
      said[kind] -= highest + math.log(sum);
    }
  }

  final int board;
  final int place;

  /// The logarithm of how likely each of the [_kinds] is.
  final said = Float64List(_kinds.length);

  /// Its length is one after [turnFrom].
  final Float32x4List shape;

  /// How likely it is that anything is there.
  late final double taken = 1 - math.exp(said[0]);

  /// Only leaves how the shape differs from the [mean].
  void turnFrom(Float32x4List mean) {
    for (var i = 0; i < shape.length; i++) {
      shape[i] -= mean[i];
    }
    final length = math.sqrt(likeness(this)) + 1e-6;
    for (var i = 0; i < shape.length; i++) {
      shape[i] = shape[i].scale(1 / length);
    }
  }

  double likeness(_Square other) {
    var sum = Float32x4.zero();
    for (var i = 0; i < shape.length; i++) {
      sum += shape[i] * other.shape[i];
    }
    return sum.x + sum.y + sum.z + sum.w;
  }
}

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
