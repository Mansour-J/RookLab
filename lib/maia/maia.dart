import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/maia/network.dart';

/// Plays like a person with a certain rating on Lichess would, mistakes included.
///
/// Maia does not calculate. It was shown millions of games between people, and knows from those how likely
/// each move is.
final class Maia {
  Maia(this._network);

  final MaiaNetwork _network;

  /// The ratings that Maia-3 was made for.
  static const ratings = (min: 600, max: 2600);

  /// How likely a person with this [rating] is to play each legal move in the last of [positions]. The ones
  /// before that are how the game got there, as far as is known, and matter too.
  Map<NormalMove, double> chances(List<Position> positions, {required int rating}) {
    final position = positions.last;
    // The network always sees the board from the side to move, as if that were White.
    final flip = position.turn == Side.white ? 0 : 56;
    final scores = _network.look(_piecesOf(positions), rating: rating, opponentRating: rating);
    final results = <NormalMove, double>{};
    for (final MapEntry(key: from, value: targets) in position.legalMoves.entries) {
      final isPawn = position.board.pawns.has(from);
      for (final to in targets.squares) {
        if (isPawn && SquareSet.backranks.has(to)) {
          for (final (index, role) in _promotions.indexed) {
            results[NormalMove(from: from, to: to, promotion: role)] = scores.of(
              from ^ flip,
              to ^ flip,
              index,
            );
          }
        } else {
          results[NormalMove(from: from, to: to)] = scores.of(
            from ^ flip,
            _targetOf(position, from, to) ^ flip,
          );
        }
      }
    }
    if (results.isEmpty) return results;
    final highest = results.values.reduce(math.max);
    var sum = 0.0;
    results.updateAll((_, score) {
      final part = math.exp(score - highest);
      sum += part;
      return part;
    });
    return results..updateAll((_, part) => part / sum);
  }

  /// In the order of the network.
  static const _kinds = [Role.pawn, Role.knight, Role.bishop, Role.rook, Role.queen, Role.king];
  static const _promotions = [Role.queen, Role.rook, Role.bishop, Role.knight];

  /// Where the king ends up when it castles, which dartchess writes as a move onto the rook.
  static int _targetOf(Position position, Square from, Square to) {
    if (!position.board.kings.has(from) || !position.board.bySide(position.turn).has(to)) return to;
    return Square.fromCoords(to > from ? File.g : File.c, from.rank);
  }

  static Float32List _piecesOf(List<Position> positions) {
    final pieces = Float32List(64 * historyLength * pieceKinds);
    for (var time = 0; time < historyLength; time++) {
      // If there were fewer positions, the first one stands for those before it.
      final index = math.max(0, positions.length - historyLength + time);
      final position = positions[index];
      final flip = position.turn == Side.white ? 0 : 56;
      for (final (square, piece) in position.board.pieces) {
        final kind = _kinds.indexOf(piece.role) + (piece.color == position.turn ? 0 : 6);
        pieces[((square ^ flip) * historyLength + time) * pieceKinds + kind] = 1;
      }
    }
    return pieces;
  }
}

/// What [Maia.chances] does.
typedef Chances = Map<NormalMove, double> Function(List<Position> positions, {required int rating});

/// Chooses a move in the last of [positions], for somebody with this [rating], who knows from [chances] what
/// people would play.
typedef ChooseFromChances = Move Function(
  Chances chances,
  List<Position> positions, {
  required int rating,
  required math.Random random,
});

/// Plays what people play.
Move chooseLikePeople(
  Chances chances,
  List<Position> positions, {
  required int rating,
  required math.Random random,
}) => pickMove(chances(positions, rating: rating), random);

/// Picks a move by its chance, so that the same position does not always get the same answer.
///
/// The least likely moves, which together happen once in twenty times, are left out. Everybody has played
/// one of those, but an opponent who does it every other game does not seem human.
NormalMove pickMove(Map<NormalMove, double> chances, math.Random random) {
  final moves = chances.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  var sum = 0.0;
  final likely = moves.takeWhile((move) {
    final isLikely = sum < 0.95;
    sum += move.value;
    return isLikely;
  }).toList();
  var left = random.nextDouble() * likely.fold(0.0, (sum, move) => sum + move.value);
  for (final MapEntry(key: move, value: chance) in likely) {
    left -= chance;
    if (left < 0) return move;
  }
  return likely.last.key;
}
