import 'dart:convert';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/library/game_report.dart';

/// A mistake of the user.
typedef MistakeFact = ({
  /// How many moves of both sides had been played with it.
  int ply,
  MistakeCause cause,
  Blow? blow,
  Tactic? tactic,
});

/// A mistake of the other side that the user could have made use of.
typedef ChanceFact = ({
  /// How many moves of both sides had been played with the user's answer.
  int ply,
  bool isTaken,
  ChanceKind kind,
  Tactic? tactic,
});

/// How some of the user's moves went.
final class MoveTotals {
  const MoveTotals({this.moves = 0, this.loss = 0, this.blunders = 0});

  final int moves;

  /// In hundredths of a pawn, all moves together.
  final int loss;
  final int blunders;

  MoveTotals operator +(MoveTotals other) => MoveTotals(
    moves: moves + other.moves,
    loss: loss + other.loss,
    blunders: blunders + other.blunders,
  );

  /// In hundredths of a pawn per move.
  double? get averageLoss => moves == 0 ? null : loss / moves;
}

/// The parts of a game by the number of the move. Which part of the game that is differs, but numbers
/// leave no doubt.
enum GamePart {
  first(1, 10),
  second(11, 20),
  third(21, 30),
  rest(31, null);

  const GamePart(this.from, this.to);

  final int from;
  final int? to;

  static GamePart of(int number) => values.firstWhere((part) => number <= (part.to ?? number));
}

/// How long the user thought about a move.
enum ThinkingTime {
  under2(2),
  under4(4),
  under10(10),
  under30(30),
  longer(null);

  const ThinkingTime(this.seconds);

  /// The time is shorter than this.
  final int? seconds;

  bool get isHasty => this == under2 || this == under4;

  static ThinkingTime of(Duration time) =>
      values.firstWhere((it) => it.seconds == null || time < Duration(seconds: it.seconds!));
}

/// What a game says about how the user plays, as far as that takes long to find out.
final class GameFacts {
  const GameFacts({
    this.isWhole = true,
    required this.playedAt,
    required this.rating,
    required this.opponentRating,
    required this.opening,
    required this.mistakes,
    required this.turningPoint,
    required this.chances,
    required this.missedMates,
    required this.hastyBlunders,
    required this.best,
    required this.end,
    required this.resigned,
    required this.parts,
    required this.times,
  });

  /// Goes up whenever the facts would be others for the same game.
  static const version = 1;

  /// The chances to win that count as a game that is still open: a pawn less than the other side.
  static const _open = 0.409;

  /// Two pawns less. From here on it is hard to hold a game.
  static const _bad = 0.324;

  /// How much one move has to give away to decide a game.
  static const _decisiveLoss = 0.25;

  /// Nobody is blamed for a mate that is longer than this.
  static const _longestMate = 5;

  /// Before this move everybody plays fast.
  static const _firstTimedMove = 11;

  /// Reads the facts about the game of [side]. The [opening] is what the game is called in a book.
  factory GameFacts.of(Game game, GameReport report, Side side, {String? opening}) {
    final moves = report.moves;
    double chancesOf(Score score) =>
        side == Side.white ? score.winningChances : 1 - score.winningChances;

    final mistakes = <MistakeFact>[];
    final chances = <ChanceFact>[];
    final missedMates = <int>[];
    final hastyBlunders = <int>[];
    var best = (ply: 0, chances: chancesOf(report.start.score));
    int? turningPoint;
    final parts = {for (final part in GamePart.values) part: const MoveTotals()};
    final times = {for (final time in ThinkingTime.values) time: const MoveTotals()};
    final spent = _timesOf(game, side);

    for (final (index, move) in moves.indexed) {
      final ply = index + 1;
      final after = chancesOf(move.after.score);
      if (after > best.chances) best = (ply: ply, chances: after);
      if (move.node.side != side) continue;

      final before = chancesOf(move.before.score);
      // Whoever comes back into the game was not decided by the move before.
      if (before >= _open) turningPoint = null;
      if (before >= _open && after <= _bad && move.loss >= _decisiveLoss) turningPoint = ply;

      final isMistake = (move.judgement?.index ?? -1) >= Judgement.mistake.index;
      if (isMistake) {
        final Punishment(:cause, :blow, :tactic) = Punishment.of(move);
        mistakes.add((ply: ply, cause: cause, blow: blow, tactic: tactic));
      }

      final mate = switch (move.before.score) {
        MateScore(:final winner, moves: final count) when winner == side => count,
        _ => null,
      };
      final stillMates = switch (move.after.score) {
        MateScore(:final winner) => winner == side,
        _ => false,
      };
      final missesMate = mate != null && !stillMates && !move.isBest;
      if (missesMate && mate <= _longestMate) missedMates.add(ply);

      if (index > 0 && moves[index - 1].loss >= Judgement.mistake.minLoss) {
        final previous = moves[index - 1];
        // In a game that is lost anyway, a small gift is no chance.
        if (move.before.line.firstOrNull case final bestMove? when before >= _bad) {
          chances.add((
            ply: ply,
            isTaken: !isMistake && !missesMate,
            kind: chanceKindOf(
              before: previous.positionBefore,
              mistake: previous.node.move,
              position: move.positionBefore,
              best: bestMove,
              isMate: mate != null && mate <= _longestMate,
              played: move.isBest ? null : move.node.move,
            ),
            tactic: tacticOf(move.positionBefore, bestMove)?.tactic,
          ));
        }
      }

      final totals = MoveTotals(
        moves: 1,
        loss: move.centipawnLoss,
        blunders: move.judgement == Judgement.blunder ? 1 : 0,
      );
      final number = move.node.number;
      final part = GamePart.of(number);
      parts[part] = parts[part]! + totals;
      if (spent[ply] case final time? when number >= _firstTimedMove) {
        final band = ThinkingTime.of(time);
        times[band] = times[band]! + totals;
        if (band.isHasty && totals.blunders > 0) hastyBlunders.add(ply);
      }
    }

    final last = moves.lastOrNull?.after.score ?? report.start.score;
    // The way back into the game may have come after the user's last move.
    if (chancesOf(last) >= _open) turningPoint = null;
    return GameFacts(
      isWhole: game.start.position == Chess.initial,
      playedAt: _timeOf(game.tags),
      rating: _ratingOf(game.tags, side),
      opponentRating: _ratingOf(game.tags, side.opposite),
      opening: opening,
      mistakes: mistakes,
      turningPoint: turningPoint,
      chances: chances,
      missedMates: missedMates,
      hastyBlunders: hastyBlunders,
      best: best,
      end: (ply: moves.length, chances: chancesOf(last)),
      resigned: hasResigned(game, side),
      parts: parts,
      times: times,
    );
  }

  /// Understands what [write] writes. Null for facts of another [version]. Throws a [FormatException] for
  /// anything else.
  static GameFacts? read(String text) {
    final json = jsonDecode(text);
    if (json is! Map || json['v'] is! int) throw FormatException('Not facts', text);
    if (json['v'] != version) return null;
    T? named<T extends Enum>(List<T> values, Object? name) =>
        name == null ? null : values.byName(name as String);
    List<Object?> list(String name) => json[name] as List<Object?>;
    Map<T, MoveTotals> totals<T extends Enum>(List<T> values, String name) => {
      for (final (index, value) in values.indexed)
        value: switch (list(name)[index]) {
          [final int moves, final int loss, final int blunders] => MoveTotals(
            moves: moves,
            loss: loss,
            blunders: blunders,
          ),
          _ => throw FormatException('Not facts', text),
        },
    };
    ({int ply, double chances}) moment(String name) => switch (json[name]) {
      [final int ply, final num chances] => (ply: ply, chances: chances.toDouble()),
      _ => throw FormatException('Not facts', text),
    };
    return GameFacts(
      isWhole: json['whole'] as bool,
      playedAt: json['at'] as String?,
      rating: json['me'] as int?,
      opponentRating: json['them'] as int?,
      opening: json['opening'] as String?,
      mistakes: [
        for (final item in list('mistakes'))
          if (item case [final int ply, final String cause, final blow, final tactic])
            (
              ply: ply,
              cause: MistakeCause.values.byName(cause),
              blow: named(Blow.values, blow),
              tactic: named(Tactic.values, tactic),
            ),
      ],
      turningPoint: json['turn'] as int?,
      chances: [
        for (final item in list('chances'))
          if (item case [final int ply, final bool isTaken, final String kind, final tactic])
            (
              ply: ply,
              isTaken: isTaken,
              kind: ChanceKind.values.byName(kind),
              tactic: named(Tactic.values, tactic),
            ),
      ],
      missedMates: list('mates').cast<int>(),
      hastyBlunders: list('hasty').cast<int>(),
      best: moment('best'),
      end: moment('end'),
      resigned: json['resigned'] as bool,
      parts: totals(GamePart.values, 'parts'),
      times: totals(ThinkingTime.values, 'times'),
    );
  }

  /// Whether it began as games do. Others are for training, and say little about how the user plays.
  final bool isWhole;

  /// Such as `2024.05.31 18:20:07`, as in PGN. What is not known is left out.
  final String? playedAt;

  final int? rating;
  final int? opponentRating;

  /// The name of the opening, without that of the variation.
  final String? opening;

  final List<MistakeFact> mistakes;

  /// The last move with which the user turned an open game into a bad one, and after which it was never
  /// open again. As [MistakeFact.ply].
  final int? turningPoint;

  final List<ChanceFact> chances;

  /// The moves that let a short mate pass, as [MistakeFact.ply].
  final List<int> missedMates;

  /// The blunders after little thought, as [MistakeFact.ply].
  final List<int> hastyBlunders;

  /// When the user stood best, and how likely it was then that they win.
  final ({int ply, double chances}) best;

  /// How it stood when the game was over.
  final ({int ply, double chances}) end;

  /// Whether the user gave up, as far as one can tell. Lichess does not say it.
  final bool resigned;

  final Map<GamePart, MoveTotals> parts;

  /// Empty totals if the game says nothing about the clock.
  final Map<ThinkingTime, MoveTotals> times;

  String write() {
    List<List<int>> totals(Iterable<MoveTotals> values) => [
      for (final MoveTotals(:moves, :loss, :blunders) in values) [moves, loss, blunders],
    ];
    double short(double chances) => (chances * 1000).round() / 1000;
    return jsonEncode({
      'v': version,
      'whole': isWhole,
      'at': playedAt,
      'me': rating,
      'them': opponentRating,
      'opening': opening,
      'mistakes': [
        for (final (:ply, :cause, :blow, :tactic) in mistakes)
          [ply, cause.name, blow?.name, tactic?.name],
      ],
      'turn': turningPoint,
      'chances': [
        for (final (:ply, :isTaken, :kind, :tactic) in chances)
          [ply, isTaken, kind.name, tactic?.name],
      ],
      'mates': missedMates,
      'hasty': hastyBlunders,
      'best': [best.ply, short(best.chances)],
      'end': [end.ply, short(end.chances)],
      'resigned': resigned,
      'parts': totals(parts.values),
      'times': totals(times.values),
    });
  }
}

int? _ratingOf(Map<String, String> tags, Side side) {
  final rating = int.tryParse(tags[side == Side.white ? 'WhiteElo' : 'BlackElo'] ?? '');
  return rating == null || rating <= 0 ? null : rating;
}

String? _timeOf(Map<String, String> tags) {
  final date = tags['UTCDate'] ?? tags['Date'];
  if (date == null || !RegExp(r'^\d{4}\.\d\d').hasMatch(date)) return null;
  return [date, if (date == tags['UTCDate']) ?tags['UTCTime']].join(' ');
}

/// Whether [side] gave up: it lost, but not on the board, and nothing says that it ended otherwise.
bool hasResigned(Game game, Side side) {
  final end = game.toStart().toEnd();
  if (end.result != Outcome.toPgnString(Outcome(winner: side.opposite))) return false;
  if (end.status is GameOver) return false;
  return !RegExp(
    'time|abandon|forfeit|disconnect|rules|mate',
    caseSensitive: false,
  ).hasMatch(game.tags['Termination'] ?? '');
}

/// How long [side] thought about each of its moves, by [MistakeFact.ply]. Empty if the game does not say.
Map<int, Duration> _timesOf(Game game, Side side) {
  final control = RegExp(r'^(\d+)(?:\+(\d+))?$').firstMatch(game.tags['TimeControl'] ?? '');
  if (control == null) return const {};
  final increment = Duration(seconds: int.parse(control[2] ?? '0'));
  final times = <int, Duration>{};
  Duration? left;
  for (final (index, node) in game.toStart().toEnd().moves.indexed) {
    if (node.side != side) continue;
    Duration? now;
    for (final comment in node.comments) {
      if (!comment.contains('[%')) continue;
      final PgnComment(:clock, :emt) = PgnComment.fromPgn(comment);
      now ??= clock;
      if (emt != null) times[index + 1] = emt;
    }
    if (left != null && now != null && !times.containsKey(index + 1)) {
      final spent = left + increment - now;
      times[index + 1] = Duration(microseconds: math.max(0, spent.inMicroseconds));
    }
    left = now;
  }
  return times;
}
