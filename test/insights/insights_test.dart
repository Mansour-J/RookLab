import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/storage/game_table.dart';

import '../support/chess.dart';
import '../support/games.dart';

/// The facts about a game of [side] in which the engine sees these [scores], the first of them before
/// the first move. A score can have the best move behind it, such as `(300, 'e2e4')`.
GameFacts _facts(Game game, Side side, List<Object> scores) {
  AnalysedPosition position(Object it) => switch (it) {
    (final Object score, final String best) => AnalysedPosition(
      score is Score ? score : PawnScore(score as int),
      [move(best)],
    ),
    final Score score => AnalysedPosition(score),
    _ => AnalysedPosition(PawnScore(it as int)),
  };
  final report = GameReport(
    game,
    GameAnalysis(depth: 16, positions: scores.map(position).toList()),
  );
  final facts = GameFacts.of(game, report, side, opening: 'Italian Game');
  // Everything that is found is also kept.
  final read = GameFacts.read(facts.write())!;
  expect(read.write(), facts.write());
  return read;
}

final _knights = Game().playAll([
  for (var i = 0; i < 2; i++) ...['g1f3', 'g8f6', 'f3g1', 'f6g8'],
]);

InsightGame _game(
  int number, {
  String result = '0-1',
  int? turningPoint,
  double best = 0.5,
  List<MistakeFact> mistakes = const [],
  List<ChanceFact> chances = const [],
  List<int> missedMates = const [],
  List<int> hastyBlunders = const [],
  bool resigned = false,
  double end = 0.1,
  int moves = 30,
  int blunders = 0,
  int loss = 900,
  String? opening,
  String playedAt = '2024.05.01',
  (int, int)? ratings,
  Map<ThinkingTime, MoveTotals> times = const {},
  Map<GamePart, MoveTotals>? parts,
}) => InsightGame.of(
  (
    id: 'game $number',
    white: 'Me',
    black: 'Other',
    event: null,
    date: null,
    result: result,
    moves: 60,
    side: 'white',
    isAnalysed: true,
    whiteAccuracy: 80,
    blackAccuracy: 90,
    link: null,
    timeControl: '300+0',
  ),
  GameFacts(
    playedAt: playedAt,
    rating: ratings?.$1,
    opponentRating: ratings?.$2,
    opening: opening,
    mistakes: mistakes,
    turningPoint: turningPoint,
    chances: chances,
    missedMates: missedMates,
    hastyBlunders: hastyBlunders,
    best: (ply: 7, chances: best),
    end: (ply: 60, chances: end),
    resigned: resigned,
    parts: {
      for (final part in GamePart.values) part: const MoveTotals(),
      GamePart.first: MoveTotals(moves: moves, blunders: blunders, loss: loss),
      ...?parts,
    },
    times: {for (final time in ThinkingTime.values) time: times[time] ?? const MoveTotals()},
  ),
)!;

void main() {
  group('the facts about a game', () {
    test('has one turning point, if the game was never open again', () {
      expect(
        _facts(_knights, Side.white, [0, 0, 0, -400, -400, -400, -400, -400, -400]).turningPoint,
        3,
      );
      // The other side gives it back, and then it goes wrong again.
      expect(
        _facts(_knights, Side.white, [0, 0, 0, -400, 0, -400, -400, -400, -400]).turningPoint,
        5,
      );
      expect(_facts(_knights, Side.white, [0, 0, 0, -400, 0, 0, 0, 0, 0]).turningPoint, isNull);
      // It comes back with the very last move.
      expect(_facts(_knights, Side.white, [0, 0, 0, 0, 0, 0, 0, -400, 0]).turningPoint, isNull);
      // Too slowly for one move to be to blame.
      expect(
        _facts(_knights, Side.white, [
          0,
          -60,
          -60,
          -160,
          -160,
          -260,
          -260,
          -360,
          -360,
        ]).turningPoint,
        isNull,
      );
      // From a won game to one that is still better.
      expect(
        _facts(_knights, Side.white, [900, 200, 200, 200, 200, 200, 200, 200, 200]).turningPoint,
        isNull,
      );
      expect(
        _facts(_knights, Side.black, [0, 0, 400, 400, 400, 400, 400, 400, 400]).turningPoint,
        2,
      );
    });

    test('knows chances and whether they were taken', () {
      final facts = _facts(_knights, Side.black, [
        0,
        (-300, 'b8c6'),
        (-300, 'f3g5'),
        (-600, 'f6h5'),
        (0, 'e2e4'),
        ...[0, 0, 0, 0],
      ]);
      expect(facts.chances.map((it) => (it.ply, it.isTaken)), [(2, true), (4, false)]);
      expect(facts.chances.first.kind, ChanceKind.quiet);
      expect(facts.mistakes.single.ply, 4);
      expect(facts.best.ply, 3);
    });

    test('counts only short mates', () {
      Score mate(int moves) => MateScore(Side.white, moves);
      expect(
        _facts(_knights, Side.white, [
          (mate(3), 'e2e4'),
          500,
          (mate(9), 'e2e4'),
          500,
          // It takes longer, but it is still a mate.
          (mate(2), 'e2e4'),
          mate(4),
          ...[500, 500, 500],
        ]).missedMates,
        [1],
      );
    });

    test('reads the clock from the eleventh move on', () {
      String clocks(int number, String time) => '{ [%clk $time] }';
      final moves = [
        for (var number = 1; number <= 12; number++) ...[
          '$number. ${number.isOdd ? 'Nf3' : 'Ng1'} ${clocks(number, '0:0${number > 10 ? 2 : 3}:${number == 12 ? '11' : '10'}')}',
          '${number.isOdd ? 'Nf6' : 'Ng8'} ${clocks(number, '0:03:00')}',
        ],
      ];
      final game = readGame('[TimeControl "180+2"]\n\n${moves.join(' ')} *').game;
      final facts = _facts(game, Side.white, List.filled(25, 0));
      expect(
        {
          for (final MapEntry(:key, :value) in facts.times.entries)
            if (value.moves > 0) key: value.moves,
        },
        // A minute and the increment for the eleventh move, and one second for the twelfth.
        {ThinkingTime.longer: 1, ThinkingTime.under2: 1},
      );
      final other = readGame(moves.join(' ')).game;
      expect(
        _facts(other, Side.white, List.filled(25, 0)).times.values.map((it) => it.moves).toSet(),
        {0},
      );
    });

    test('says who gave up', () {
      bool resigned(String tags, {Side side = Side.black}) =>
          _facts(readGame('$tags\n\n1. e4 e5 1-0').game, side, [0, 0, 0]).resigned;
      expect(resigned('[Termination "Normal"]'), isTrue);
      expect(resigned('[Termination "somebody won by resignation"]'), isTrue);
      expect(resigned('[Termination "Normal"]', side: Side.white), isFalse);
      expect(resigned('[Termination "Time forfeit"]'), isFalse);
      expect(resigned('[Termination "somebody won - game abandoned"]'), isFalse);
      final mate = readGame('1. f3 e5 2. g4 Qh4# 0-1').game;
      expect(_facts(mate, Side.white, [0, 0, 0, 0, 0]).resigned, isFalse);
    });

    test('reads ratings and the time from the tags', () {
      final game = readGame(
        '[UTCDate "2024.05.31"]\n[UTCTime "18:20:07"]\n[WhiteElo "1500"]\n[BlackElo "?"]\n\n1. e4 *',
      ).game;
      final facts = _facts(game, Side.black, [0, 0]);
      expect(facts.playedAt, '2024.05.31 18:20:07');
      expect((facts.rating, facts.opponentRating), (null, 1500));
      expect(
        _facts(readGame('[Date "????.??.??"]\n\n1. e4 *').game, Side.white, [0, 0]).playedAt,
        isNull,
      );
    });

    test('of another version are found again', () {
      expect(GameFacts.read('{"v": 0}'), isNull);
      expect(() => GameFacts.read('[]'), throwsFormatException);
    });
  });

  group('all games together', () {
    List<InsightGame> plain(int count, {int from = 100}) => [
      for (var i = 0; i < count; i++) _game(from + i, result: '1-0', best: 0.6, end: 0.9),
    ];

    test('say nothing while there are too few', () {
      final insights = Insights([_game(1, turningPoint: 5), ...plain(8)]);
      expect(insights.hasEnough, isFalse);
      expect(insights.findings, isEmpty);
      expect(insights.strengths, isEmpty);
    });

    test('the main finding is the one in the most games, and always a cause', () {
      final insights = Insights([
        for (var i = 0; i < 3; i++) _game(i, turningPoint: 21),
        for (var i = 3; i < 5; i++) _game(i, best: 0.9),
        for (var i = 5; i < 10; i++) _game(i, resigned: true, end: 0.4),
        ...plain(10),
      ]);
      expect(insights.mainFinding, Finding.oneMistake);
      expect(insights.findings, [Finding.oneMistake, Finding.unconverted, Finding.resigned]);
      expect(insights.of(Finding.oneMistake).map((it) => it.ply), [21, 21, 21]);
      expect(insights.topic(Finding.resigned.id), Finding.resigned);
      expect(insights.topic('nothing'), isNull);
    });

    test('winning won games is either a strength or a habit to work on, and never both', () {
      Insights of({required int won, required int drawn}) => Insights([
        for (var i = 0; i < won; i++) _game(i, result: '1-0', best: 0.9),
        for (var i = 0; i < drawn; i++) _game(50 + i, result: '1/2-1/2', best: 0.9),
        ...plain(10),
      ]);
      for (final (won, drawn, isStrength) in [(3, 1, true), (2, 1, false), (0, 4, false)]) {
        final insights = of(won: won, drawn: drawn);
        expect(insights.strengths.contains(Strength.converted), isStrength);
        expect(insights.findings.contains(Finding.unconverted), !isStrength);
      }
    });

    test('giving up counts only where the game was open, and as a habit', () {
      Insights of(List<double> ends) => Insights([
        for (final (index, end) in ends.indexed) _game(index, resigned: true, end: end),
        ...plain(10),
      ]);
      expect(of([0.4, 0.4]).findings, isEmpty);
      expect(of([0.1, 0.1, 0.1, 0.4, 0.9]).findings, isEmpty);
      expect(of([0.3, 0.4, 0.6]).findings, [Finding.resigned]);
    });

    test('a hurry has to stand out', () {
      Insights of({required int hasty, required int calm}) => Insights([
        for (var i = 0; i < 10; i++)
          _game(
            i,
            result: '1-0',
            hastyBlunders: [31],
            times: {
              ThinkingTime.under2: MoveTotals(moves: 10, blunders: hasty),
              ThinkingTime.longer: MoveTotals(moves: 20, blunders: calm),
            },
          ),
      ]);
      expect(of(hasty: 2, calm: 1).findings, [Finding.hurry]);
      expect(of(hasty: 1, calm: 2).findings, isEmpty);
    });

    test('an opening has to go much worse than the others', () {
      final insights = Insights([
        for (var i = 0; i < 8; i++)
          _game(i, opening: 'Bird Opening', result: i < 6 ? '0-1' : '1-0'),
        for (var i = 8; i < 30; i++) _game(i, opening: 'Italian Game', result: '1-0'),
      ]);
      expect(insights.weakOpening?.key.name, 'Bird Opening');
      expect(insights.of(Finding.opening), hasLength(6));
      expect(insights.openings.first.key.name, 'Italian Game');
    });

    test('a part of the game has to go much worse than the others', () {
      final insights = Insights([
        for (var i = 0; i < 10; i++)
          _game(
            i,
            result: '1-0',
            loss: 200,
            moves: 10,
            parts: {GamePart.second: const MoveTotals(moves: 10, loss: 1500)},
          ),
      ]);
      expect(insights.weakPart, GamePart.second);
      expect(insights.findings, [Finding.weakPart]);
    });

    test('ideas have a level once there were enough chances', () {
      Insights of({required int taken, required int missed, int allowed = 0}) => Insights([
        _game(
          1,
          chances: [
            for (var i = 0; i < taken + missed; i++)
              (ply: i, isTaken: i < taken, kind: ChanceKind.movedFree, tactic: null),
          ],
          mistakes: [
            for (var i = 0; i < 10; i++)
              (
                ply: i,
                cause: i < allowed ? MistakeCause.freePiece : MistakeCause.position,
                blow: null,
                tactic: null,
              ),
          ],
        ),
      ]);
      expect(of(taken: 5, missed: 4).levelOf(Idea.freePiece), IdeaLevel.unknown);
      expect(of(taken: 9, missed: 1).levelOf(Idea.freePiece), IdeaLevel.mastered);
      expect(of(taken: 6, missed: 4).levelOf(Idea.freePiece), IdeaLevel.learning);
      expect(of(taken: 4, missed: 6).levelOf(Idea.freePiece), IdeaLevel.needsWork);
      expect(of(taken: 9, missed: 1, allowed: 5).levelOf(Idea.freePiece), IdeaLevel.needsWork);
      final insights = of(taken: 9, missed: 1, allowed: 5);
      expect(insights.of(ChanceKind.movedFree), hasLength(1));
      expect(insights.of(Strength.chancesTaken), hasLength(9));
      expect(insights.of(const IdeaTopic(Idea.freePiece, IdeaUse.allowed)), hasLength(5));
    });

    test('strengths, months and opponents', () {
      final insights = Insights([
        _game(1, result: '1-0', best: 0.9, ratings: (1500, 1750)),
        _game(2, result: '1/2-1/2', playedAt: '2024.03.02', ratings: (1500, 1490), blunders: 1),
        ...plain(10),
      ]);
      expect(insights.strengths, [Strength.converted, Strength.clean, Strength.strongerHeld]);
      expect(insights.of(Strength.clean), hasLength(11));
      expect(insights.outOf(Strength.clean), 12);
      expect(insights.months.keys, ['2024-03', '2024-05']);
      expect(insights.opponents[OpponentLevel.muchStronger], hasLength(1));
      expect(insights.opponents[OpponentLevel.similar], hasLength(1));
      expect(insights.record.score, closeTo(11.5 / 12, 0.001));
    });

    test('no two topics have the same address', () {
      final ids = [
        for (final topic in <Topic>[
          ...Finding.values,
          ...Strength.values,
          ...MistakeCause.values,
          ...Blow.values,
          ...ChanceKind.values,
          ...IdeaTopic.values,
        ])
          topic.id,
      ];
      expect(ids.toSet(), hasLength(ids.length));
    });
  });

  test('the filter', () {
    final game = _game(1);
    final now = DateTime(2024, 6, 1);
    bool lets(InsightFilter filter) => filter.lets(game, now);
    expect(lets(const InsightFilter()), isTrue);
    expect(lets(const InsightFilter(side: Side.black)), isFalse);
    expect(lets(const InsightFilter(period: InsightPeriod.month)), isFalse);
    expect(lets(const InsightFilter(period: InsightPeriod.quarter)), isTrue);
  });

  test('games that cannot be read are left out', () async {
    final facts = findFacts(
      [
        (id: 'opera', pgn: operaGame, analysis: operaAnalysis, side: 'black'),
        (id: 'broken', pgn: operaGame, analysis: '{}', side: 'black'),
      ],
      {'rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq -': 'King’s Knight: Something'},
    );
    expect(facts.keys, ['opera']);
    final opera = GameFacts.read(facts['opera']!)!;
    expect(opera.opening, 'King’s Knight');
    // It went wrong step by step.
    expect(opera.turningPoint, isNull);
    expect(opera.mistakes, isNotEmpty);
    expect(opera.resigned, isFalse);
  });

  test('GameRow without a side says nothing', () {
    final row = _game(1).row;
    final GameRow nobody = (
      id: row.id,
      white: row.white,
      black: row.black,
      event: null,
      date: null,
      result: row.result,
      moves: row.moves,
      side: null,
      isAnalysed: true,
      whiteAccuracy: null,
      blackAccuracy: null,
      link: null,
      timeControl: null,
    );
    expect(InsightGame.of(nobody, _game(1).facts), isNull);
  });
}
