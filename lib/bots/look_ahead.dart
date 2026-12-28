import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/stage.dart';

/// What the programs of the past have in common: they look a fixed number of moves ahead, and expect the
/// best answer to each. What sets them apart is which moves they look at, and how they judge what comes out.
abstract class LookAhead {
  LookAhead(this.random);

  final math.Random random;

  /// More than any position is worth.
  static const _mate = 1e12;

  /// The moves to look at, the most promising first. That order only saves time, unless two moves turn out
  /// to be equally good: then the first is played.
  List<Candidate> choose(Stage stage) => stage.moves..sort(_byWhatIsTaken);

  /// What [stage] is worth to the side to move, without looking further ahead. Only a value between [low]
  /// and [high] has to be right. Beyond them, it is enough to say on which side it is.
  double judge(Stage stage, double low, double high);

  /// The best move, looking [depth] moves ahead. There has to be a legal one.
  Move pick(Stage stage, {required int depth}) {
    Candidate? best;
    var bestValue = double.negativeInfinity;
    for (final candidate in choose(stage)) {
      final value = -search(stage.play(candidate), depth - 1, double.negativeInfinity, -bestValue);
      if (value > bestValue) {
        best = candidate;
        bestValue = value;
      }
    }
    return best!.move;
  }

  /// What [stage] is worth to the side to move. This is alpha-beta search: it leaves a position alone as soon
  /// as it is clear that one of the sides would not have let it come to that.
  double search(Stage stage, int depth, double low, double high) {
    if (stage.isDraw) return 0;
    if (depth == 0) return judge(stage, low, high);
    if (stage.moves.isEmpty) return withoutMoves(stage, depth);
    var best = low;
    for (final candidate in choose(stage)) {
      final value = -search(stage.play(candidate), depth - 1, -high, -best);
      if (value > best) best = value;
      if (best >= high) break;
    }
    return best;
  }

  /// What it is worth to have no legal move. The more [depth] is left, the sooner the mate, and the worse.
  static double withoutMoves(Stage stage, int depth) =>
      stage.position.isCheck ? -(_mate + depth) : 0;

  /// First what takes a valuable piece, and does so with a cheap one.
  static int _byWhatIsTaken(Candidate a, Candidate b) => _gain(b).compareTo(_gain(a));

  static int _gain(Candidate candidate) {
    final taken = candidate.taken;
    final promotion = candidate.promotion;
    if (taken == null && promotion == null) return 0;
    return 100 *
            ((taken == null ? 0 : valueOf(taken)) +
                (promotion == null ? 0 : valueOf(promotion) - 1)) -
        valueOf(candidate.role);
  }

  /// What a piece is worth in pawns. Nothing is worth a king.
  static int valueOf(Role role) => switch (role) {
    Role.pawn => 1,
    Role.knight || Role.bishop => 3,
    Role.rook => 5,
    Role.queen => 9,
    Role.king => 100,
  };
}
