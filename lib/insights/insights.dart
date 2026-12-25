import 'package:dartchess/dartchess.dart' show Outcome, Side;
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/game_table.dart';

/// Where to look in a game: after how many moves of both sides.
typedef Occurrence = ({String game, int ply});

/// Something that costs the user points.
enum Finding implements Topic {
  /// One move turned an open game into a lost one.
  oneMistake,

  /// A big advantage did not become a win.
  unconverted,
  missedMates,

  /// Many blunders came after little thought.
  hurry,

  /// One opening goes worse than the others.
  opening,

  /// The user gave up in a position that was not lost.
  resigned,

  /// One part of the game goes worse than the others.
  weakPart;

  @override
  String get id => 'finding-$name';

  /// Whether it says why games are lost. The others only say where or how.
  bool get isCause => this != resigned && this != weakPart;
}

/// Something that the user does well.
enum Strength implements Topic {
  /// Making use of the mistakes of others.
  chancesTaken,

  /// Winning won games.
  converted,

  /// Long games without a blunder.
  clean,

  /// Not losing to players with a much higher rating.
  strongerHeld;

  @override
  String get id => 'strength-$name';
}

/// An idea that every player learns: one of the tactics, or a piece that nothing protects.
enum Idea {
  freePiece(null),
  fork(Tactic.fork),
  pin(Tactic.pin),
  skewer(Tactic.skewer),
  discoveredAttack(Tactic.discoveredAttack);

  const Idea(this._tactic);

  final Tactic? _tactic;

  bool _isIn(ChanceFact chance) => _tactic == null
      ? chance.kind == ChanceKind.movedFree || chance.kind == ChanceKind.otherLoose
      : chance.tactic == _tactic;

  bool _isBehind(MistakeFact mistake) => _tactic == null
      ? mistake.cause == MistakeCause.freePiece
      : mistake.cause != MistakeCause.mate && mistake.tactic == _tactic;
}

/// What happened with an [Idea]: the user used it, missed it, or allowed it.
enum IdeaUse { taken, missed, allowed }

final class IdeaTopic implements Topic {
  const IdeaTopic(this.idea, this.use);

  static final values = [
    for (final idea in Idea.values)
      for (final use in IdeaUse.values) IdeaTopic(idea, use),
  ];

  final Idea idea;
  final IdeaUse use;

  @override
  String get id => 'idea-${idea.name}-${use.name}';

  @override
  bool operator ==(Object other) => other is IdeaTopic && other.idea == idea && other.use == use;

  @override
  int get hashCode => Object.hash(idea, use);
}

/// How well the user knows an [Idea].
enum IdeaLevel { mastered, learning, needsWork, unknown }

/// How several games ended for the user.
final class Record {
  Record(Iterable<InsightGame> games) {
    for (final game in games) {
      switch (game.points) {
        case 1:
          wins++;
        case 0:
          losses++;
        default:
          draws++;
      }
    }
  }

  int wins = 0;
  int draws = 0;
  int losses = 0;

  int get games => wins + draws + losses;

  /// From 0 to 1. A draw is half a win.
  double get score => games == 0 ? 0 : (wins + draws / 2) / games;
}

/// A finished and analysed game of the user.
final class InsightGame {
  InsightGame._(this.row, this.facts, this.side, this.points);

  /// Null if the game says nothing about the user: it has no result, nobody knows who they were, or it
  /// did not begin at the start.
  static InsightGame? of(GameRow row, GameFacts facts) {
    final side = row.userSide;
    final outcome = Outcome.fromPgn(row.result);
    if (side == null || outcome == null || !facts.isWhole) return null;
    final points = switch (outcome.winner) {
      null => 0.5,
      final winner => winner == side ? 1.0 : 0.0,
    };
    return InsightGame._(row, facts, side, points);
  }

  final GameRow row;
  final GameFacts facts;
  final Side side;

  /// 1 for a win, 0.5 for a draw and 0 for a loss.
  final double points;

  bool get isWon => points == 1;
  bool get isLost => points == 0;

  late final GameSpeed? speed = GameSpeed.of(row.timeControl);

  double? get accuracy => side == Side.white ? row.whiteAccuracy : row.blackAccuracy;

  /// Such as `2024-05`.
  String? get month => switch (facts.playedAt) {
    final time? => time.substring(0, 7).replaceFirst('.', '-'),
    null => null,
  };

  int? get ratingGap => switch (facts) {
    GameFacts(:final rating?, :final opponentRating?) => opponentRating - rating,
    _ => null,
  };

  late final MoveTotals totals = facts.parts.values.fold(
    const MoveTotals(),
    (sum, part) => sum + part,
  );
}

/// The opponents by how their rating compares with that of the user.
enum OpponentLevel {
  muchWeaker(-200),
  weaker(-50),
  similar(50),
  stronger(200),
  muchStronger(null);

  const OpponentLevel(this._below);

  final int? _below;

  static OpponentLevel of(int gap) =>
      values.firstWhere((level) => level._below == null || gap < level._below);
}

/// One opening with one colour.
typedef OpeningKey = ({String name, Side side});

/// What the games of the user say together.
///
/// It counts, and does not guess: it does not know why somebody makes a mistake. It also says nothing
/// where there are too few cases.
final class Insights {
  Insights(Iterable<InsightGame> games) : games = List.unmodifiable(games);

  /// With fewer games, what they have in common is chance.
  static const minGames = 10;

  /// The chances to win with three pawns more, which players at any level should make something of.
  static const _winning = 0.751;
  static const _losing = 1 - _winning;

  final List<InsightGame> games;

  bool get hasEnough => games.length >= minGames;

  late final Record record = Record(games);
  late final List<InsightGame> lost = games.where((game) => game.isLost).toList();

  late final MoveTotals totals = _sum(games.map((game) => game.totals));

  static MoveTotals _sum(Iterable<MoveTotals> all) =>
      all.fold(const MoveTotals(), (sum, totals) => sum + totals);

  late final double? accuracy = _average([for (final game in games) ?game.accuracy]);

  static double? _average(List<double> values) =>
      values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;

  /// The games in which the user had a big advantage.
  late final List<InsightGame> ahead = games
      .where((game) => game.facts.best.chances >= _winning)
      .toList();

  int get chances => games.fold(0, (sum, game) => sum + game.facts.chances.length);

  int get mistakes => games.fold(0, (sum, game) => sum + game.facts.mistakes.length);

  /// The games that were long enough to blunder in.
  late final List<InsightGame> long = games
      .where((game) => game.totals.moves >= _longGame)
      .toList();
  static const _longGame = 20;

  late final List<InsightGame> againstMuchStronger = games
      .where((game) => (game.ratingGap ?? 0) >= 200)
      .toList();

  late final Map<GamePart, MoveTotals> parts = {
    for (final part in GamePart.values) part: _sum(games.map((game) => game.facts.parts[part]!)),
  };

  late final Map<ThinkingTime, MoveTotals> times = {
    for (final time in ThinkingTime.values)
      time: _sum(games.map((game) => game.facts.times[time]!)),
  };

  late final MoveTotals timed = _sum(times.values);
  late final MoveTotals hasty = _sum([
    for (final MapEntry(key: time, value: totals) in times.entries)
      if (time.isHasty) totals,
  ]);

  /// The part of the game in which the user loses most, if it stands out.
  late final GamePart? weakPart = () {
    final average = totals.averageLoss;
    if (average == null) return null;
    final candidates = [
      for (final part in GamePart.values)
        if (games.where((game) => game.facts.parts[part]!.moves > 0).length >= minGames) part,
    ]..sort((a, b) => parts[b]!.averageLoss!.compareTo(parts[a]!.averageLoss!));
    final worst = candidates.firstOrNull;
    return worst != null && parts[worst]!.averageLoss! >= 1.15 * average ? worst : null;
  }();

  /// The openings of the user, those played most often first.
  late final List<({OpeningKey key, Record record})> openings = () {
    final byOpening = <OpeningKey, List<InsightGame>>{};
    for (final game in games) {
      if (game.facts.opening case final name?) {
        (byOpening[(name: name, side: game.side)] ??= []).add(game);
      }
    }
    return [
      for (final MapEntry(:key, value: games) in byOpening.entries)
        (key: key, record: Record(games)),
    ]..sort((a, b) => b.record.games.compareTo(a.record.games));
  }();

  /// The opening that costs the most games, if one goes much worse than the others.
  late final ({OpeningKey key, Record record})? weakOpening = (openings.where((it) {
    final Record(:games, :losses, :score) = it.record;
    return games >= 8 && losses >= 5 && score <= record.score - 0.12;
  }).toList()..sort((a, b) => b.record.losses.compareTo(a.record.losses))).firstOrNull;

  /// The games of each month, the oldest month first.
  late final Map<String, List<InsightGame>> months = () {
    final months = <String, List<InsightGame>>{};
    for (final game in games) {
      if (game.month case final month?) (months[month] ??= []).add(game);
    }
    return {for (final month in months.keys.toList()..sort()) month: months[month]!};
  }();

  late final Map<OpponentLevel, List<InsightGame>> opponents = {
    for (final level in OpponentLevel.values)
      level: [
        for (final game in games)
          if (game.ratingGap case final gap? when OpponentLevel.of(gap) == level) game,
      ],
  };

  /// The moments that each [Topic] is about, the latest game first.
  late final Map<Topic, List<Occurrence>> occurrences = _occurrences();

  List<Occurrence> of(Topic topic) => occurrences[topic] ?? const [];

  Topic? topic(String id) => occurrences.keys.where((topic) => topic.id == id).firstOrNull;

  /// How many different games a topic is in.
  int gamesWith(Topic topic) => of(topic).map((it) => it.game).toSet().length;

  /// What costs the user the most, that which is in the most games first. The first is what to work on,
  /// unless it does not say why games are lost.
  late final List<Finding> findings = !hasEnough
      ? const []
      : (Finding.values.where(_isHabit).toList()..sort((a, b) {
          if (a.isCause != b.isCause) return a.isCause ? -1 : 1;
          return gamesWith(b).compareTo(gamesWith(a));
        }));

  bool _isHabit(Finding finding) => switch (finding) {
    Finding.unconverted => of(finding).length > _unconvertedShare * ahead.length,
    _ => of(finding).isNotEmpty,
  };

  /// What to work on first.
  Finding? get mainFinding => findings.where((finding) => finding.isCause).firstOrNull;

  late final List<Strength> strengths = !hasEnough
      ? const []
      : [
          for (final strength in Strength.values)
            if (of(strength).length case final count when count > 0)
              if (count >= _shareOf(strength) * outOf(strength)) strength,
        ];

  /// How often something has to go well to be a strength. Nobody expects to hold every game against
  /// a much stronger player.
  static double _shareOf(Strength strength) => switch (strength) {
    Strength.converted => 1 - _unconvertedShare,
    Strength.strongerHeld => 0.35,
    Strength.chancesTaken || Strength.clean => 0.6,
  };

  /// A big advantage that is lost more often than this is a habit. Everybody loses one now and then.
  static const _unconvertedShare = 0.25;

  /// Out of how many cases a strength is counted.
  int outOf(Strength strength) => switch (strength) {
    Strength.chancesTaken => chances,
    Strength.converted => ahead.length,
    Strength.clean => long.length,
    Strength.strongerHeld => againstMuchStronger.length,
  };

  /// How many chances of a kind it takes to say something about the user.
  static const _minChances = 10;

  IdeaLevel levelOf(Idea idea) {
    int count(IdeaUse use) => of(IdeaTopic(idea, use)).length;
    final taken = count(IdeaUse.taken);
    final all = taken + count(IdeaUse.missed);
    final allowed = count(IdeaUse.allowed);
    final allowedShare = mistakes == 0 ? 0.0 : allowed / mistakes;
    if (allowed >= 5 && allowedShare >= 0.2 || all >= _minChances && taken / all < 0.5) {
      return IdeaLevel.needsWork;
    }
    if (all < _minChances) return IdeaLevel.unknown;
    return taken / all >= 0.8 ? IdeaLevel.mastered : IdeaLevel.learning;
  }

  /// Whether the user blunders in hurried moves much more often than in others.
  bool get _isHasty {
    if (timed.blunders < 15 || timed.moves < 200 || hasty.moves == 0) return false;
    return hasty.blunders / timed.blunders >= 1.3 * hasty.moves / timed.moves;
  }

  Map<Topic, List<Occurrence>> _occurrences() {
    final found = <Topic, List<Occurrence>>{};
    void add(Topic topic, InsightGame game, int ply) =>
        (found[topic] ??= []).add((game: game.row.id, ply: ply));

    final newestFirst = [...games]
      ..sort((a, b) => (b.facts.playedAt ?? '').compareTo(a.facts.playedAt ?? ''));
    for (final game in newestFirst) {
      final facts = game.facts;
      if (facts.turningPoint case final ply? when game.isLost) add(Finding.oneMistake, game, ply);
      if (facts.best case (:final ply, :final chances) when chances >= _winning) {
        add(game.isWon ? Strength.converted : Finding.unconverted, game, ply);
      }
      for (final ply in facts.missedMates) {
        add(Finding.missedMates, game, ply);
      }
      // A player who is ahead does not give up, unless the game says so. It was probably the clock.
      if (facts.resigned && facts.end.chances > _losing && facts.end.chances < _winning) {
        add(Finding.resigned, game, facts.end.ply);
      }
      if (_isHasty) {
        for (final ply in facts.hastyBlunders) {
          add(Finding.hurry, game, ply);
        }
      }
      if (weakOpening?.key == (name: facts.opening, side: game.side) && game.isLost) {
        add(Finding.opening, game, _worstOf(facts));
      }
      if (weakPart case final part?) {
        final totals = facts.parts[part]!;
        // A pawn per move.
        if (totals.moves > 0 && totals.averageLoss! >= 100) {
          add(Finding.weakPart, game, _worstOf(facts, part));
        }
      }

      for (final (:ply, :cause, :blow, :tactic) in facts.mistakes) {
        add(cause, game, ply);
        if (blow != null) add(blow, game, ply);
        for (final idea in Idea.values) {
          if (idea._isBehind((ply: ply, cause: cause, blow: blow, tactic: tactic))) {
            add(IdeaTopic(idea, IdeaUse.allowed), game, ply);
          }
        }
      }
      for (final chance in facts.chances) {
        add(chance.isTaken ? Strength.chancesTaken : chance.kind, game, chance.ply);
        for (final idea in Idea.values) {
          if (!idea._isIn(chance)) continue;
          add(IdeaTopic(idea, chance.isTaken ? IdeaUse.taken : IdeaUse.missed), game, chance.ply);
        }
      }

      if (game.totals.moves >= _longGame && game.totals.blunders == 0) {
        add(Strength.clean, game, facts.end.ply);
      }
      if ((game.ratingGap ?? 0) >= 200 && !game.isLost) {
        add(Strength.strongerHeld, game, facts.end.ply);
      }
    }
    if ((found[Finding.resigned]?.length ?? 0) < _minResigned) found.remove(Finding.resigned);
    return found;
  }

  /// Giving up too early once or twice is no habit.
  static const _minResigned = 3;

  /// Where to look in a game that is about more than one move.
  static int _worstOf(GameFacts facts, [GamePart? part]) {
    if (facts.turningPoint case final ply? when part == null) return ply;
    return facts.mistakes
            .where((it) => part == null || GamePart.of((it.ply + 1) ~/ 2) == part)
            .firstOrNull
            ?.ply ??
        0;
  }
}
