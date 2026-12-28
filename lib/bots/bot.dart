import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/bernstein.dart';
import 'package:rooklab/bots/foresight.dart';
import 'package:rooklab/bots/idea.dart';
import 'package:rooklab/bots/openings.dart';
import 'package:rooklab/bots/sargon.dart';
import 'package:rooklab/bots/stage.dart';
import 'package:rooklab/bots/tastes.dart';
import 'package:rooklab/bots/turochamp.dart';
import 'package:rooklab/maia/maia.dart';

/// Somebody to play against, besides Maia and Stockfish.
sealed class Bot {
  /// As it is called everywhere. Names are the same in every language.
  String get title;
}

/// Our own opponents. Maia tells them how likely people with a certain rating are to play each move, and
/// each has its own taste in that. So they play like people too, but like people of very different kinds.
///
/// The names of these values are stored. Never change them.
enum Character implements Bot {
  /// Brings out its queen at once.
  comet('Comet', boost: (260, 40)),

  /// Takes what it can get.
  magnet('Magnet', boost: (160, 370)),

  /// Goes for the king, whatever that costs.
  spark('Spark', boost: (340, 360)),

  /// Castles, defends everything, and waits.
  granite('Granite', boost: (-260, 240)),

  /// Leaves the other pieces nowhere to go.
  clamp('Clamp', boost: (-50, 440)),

  /// Exchanges what it can, and is at home in the endgame.
  frost('Frost', boost: (-50, 280)),

  /// Plays what people are likely to answer wrongly.
  mirage('Mirage', boost: (40, -500)),

  /// Copies the moves of the other side.
  echo('Echo', boost: (470, 120));

  const Character(this.title, {required this.boost});

  @override
  final String title;

  /// How much higher the rating of the people is whose moves it chooses from: at the lowest of [ratings], and
  /// at the highest. This makes up for what its taste costs or wins, so that all of them are about as strong
  /// as Maia with the same rating. It comes from many games against Maia.
  final (int, int) boost;

  /// The ratings that it can be given.
  static const ratings = (min: 600, max: 2200);

  /// Chooses a move in the last of [positions], for somebody with this [rating]. The positions before that
  /// are how the game got there.
  NormalMove choose(
    Chances chances,
    List<Position> positions, {
    required int rating,
    required math.Random random,
  }) {
    final position = positions.last;
    final known = switch (openings[this]) {
      // Now and then it feels like something else.
      final repertoire? when random.nextInt(10) > 0 => movesFrom(position, repertoire),
      _ => const <NormalMove>[],
    };
    if (known.isNotEmpty) return known[random.nextInt(known.length)];

    final progress = (rating - ratings.min) / (ratings.max - ratings.min);
    final (low, high) = boost;
    final expected = chances(
      positions,
      rating: (rating + low + (high - low) * progress).round().clamp(
        Maia.ratings.min,
        Maia.ratings.max,
      ),
    );
    // Stronger players do not give in to their taste as much.
    final zeal = 1.2 - 0.5 * progress;
    final before = Outlook(position);
    final last = positions.length < 2 ? null : _moveTo(position, positions[positions.length - 2]);
    final ideas = [for (final move in expected.keys) Idea(before, move, last: last)];
    final weights = {
      for (final idea in ideas)
        idea.move: expected[idea.move]! * math.exp(zeal * tasteOf(this, idea)),
    };
    if (this == mirage) {
      _preferTraps(ideas, weights, Foresight(chances, positions, rating: rating), zeal);
    }
    final sum = weights.values.reduce((a, b) => a + b);
    return pickMove(weights..updateAll((_, weight) => weight / sum), random);
  }

  /// Leaves only the likeliest of [ideas], because each takes a while to think about.
  static void _preferTraps(
    List<Idea> ideas,
    Map<NormalMove, double> weights,
    Foresight foresight,
    double zeal,
  ) {
    ideas.sort((a, b) => weights[b.move]!.compareTo(weights[a.move]!));
    for (final (index, idea) in ideas.indexed) {
      final isLikely = index == 0 || index < 6 && weights[idea.move]! > 0.02;
      weights.update(
        idea.move,
        // Even the best trap is not all that counts, or it would always set the same one.
        (weight) => isLikely ? weight * math.exp(zeal * math.min(4, foresight.trapIn(idea))) : 0,
      );
    }
  }

  /// The move that led to [position] from the one [before] it.
  static NormalMove? _moveTo(Position position, Position before) => [
    for (final Candidate(:move) in candidatesIn(before))
      if (before.playUnchecked(move).board == position.board) move,
  ].firstOrNull;
}

/// Chess programs of the past.
///
/// The names of these values are stored. Never change them.
enum Classic implements Bot {
  turochamp('Turochamp', depths: [1, 2], strengths: [1050, 1600]),
  bernstein('Bernstein', depths: [2, 4], strengths: [1050, 1150]),
  sargon('Sargon', depths: [1, 2, 3, 4], strengths: [950, 1100, 1850, 2100]);

  const Classic(this.title, {required this.depths, required this.strengths});

  @override
  final String title;

  /// How many moves it looks ahead at each level.
  final List<int> depths;

  /// The rating with which Maia is about as strong, at each level. It comes from many games against Maia.
  final List<int> strengths;

  int get levels => depths.length;

  /// Its move after [moves] from [start], at a [level] from 1 to [levels].
  Move choose(Position start, List<Move> moves, {required int level, required math.Random random}) {
    final program = switch (this) {
      turochamp => Turochamp(random),
      bernstein => Bernstein(random),
      sargon => Sargon(random),
    };
    return program.pick(Stage.after(start, moves), depth: depths[level - 1]);
  }
}
