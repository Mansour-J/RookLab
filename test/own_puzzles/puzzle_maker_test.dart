import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/own_puzzles/puzzle_maker.dart';
import 'package:rooklab/training/puzzles.dart';

import '../support/chess.dart';
import '../support/games.dart';

/// White has a clear answer at each of its moves in [_longLine].
const _advantage = 'r1b3k1/pp3p1p/2pp2p1/8/2P2q2/2N1r2P/PP2BPP1/R2Q1K1R w - - 0 17';
const _longLine = [
  ...['d1d2', 'e3h3', 'h1h3', 'c8h3', 'g2h3', 'f4d2'],
  ...['c3e4', 'd2e2', 'f1e2', 'd6d5', 'c4d5'],
];

/// Black mates with `d8g5`, `g6h7` and `g5g7`.
const _mate = '3q1k2/p7/1p2Q1Kp/5P2/1P4P1/P7/8/8 b - - 6 57';

/// Says what a test tells it to, seen from the side that moves: `600`, or `#2` for a mate that it gives,
/// or `#-2` for one that it gets.
class _Engine {
  final _answers = <String, List<(Object, String)>>{};
  final asked = <({String moves, int lines, int depth})>[];

  void at(List<String> moves, List<(Object, String)> lines) => _answers[moves.join(' ')] = lines;

  Future<List<EngineLine>> ask(
    Position start,
    List<Move> moves, {
    required int lines,
    required int depth,
  }) async {
    final key = moves.map((it) => it.uci).join(' ');
    asked.add((moves: key, lines: lines, depth: depth));
    final turn = moves.length.isEven ? start.turn : start.turn.opposite;
    return [
      for (final (score, uci)
          in _answers[key] ?? (throw StateError('Nobody said what comes: $key')))
        EngineLine(score: _score(score, turn), moves: [move(uci)]),
    ].take(lines).toList();
  }
}

Score _score(Object score, Side turn) => switch (score) {
  final int points => PawnScore(turn == Side.white ? points : -points),
  _ => switch (int.parse((score as String).substring(1))) {
    final moves when moves < 0 => MateScore(turn.opposite, -moves),
    final moves => MateScore(turn, moves),
  },
};

/// Makes a puzzle of a game with one move: [played] instead of the first that the engine has at the start.
Future<MissedPuzzle?> _make(
  String fen,
  _Engine engine, {
  required String played,
  Object after = 0,
  Map<String, String> tags = const {},
}) {
  final game = Game.from(gameFrom(fen, [played]).start, tags: tags);
  final [(score, best), ...] = engine._answers['']!;
  final turn = game.start.position.turn;
  final report = GameReport(
    game,
    GameAnalysis(
      limit: const EngineLimit(depth: 16),
      positions: [
        AnalysedPosition(_score(score, turn), [move(best)]),
        AnalysedPosition(_score(after, turn)),
      ],
    ),
  );
  expect(missedChances(game, report, turn), [0]);
  return PuzzleMaker(engine.ask).make(game, report, 0);
}

Future<List<String>?> _lineOf(String fen, _Engine engine, {String? played}) async {
  final puzzle = await _make(
    fen,
    engine,
    played:
        played ??
        (fen == _mate
            ? 'a7a6'
            : fen == _advantage
            ? 'a2a3'
            : 'h1g1'),
  );
  return puzzle?.line.map((it) => it.uci).toList();
}

/// Some other move than [best] that is legal after [moves].
String _other(String fen, List<String> moves, String best) {
  final position = moves.fold(positionFrom(fen), (position, uci) => position.play(move(uci)));
  return [
    for (final MapEntry(key: from, value: targets) in position.legalMoves.entries)
      for (final to in targets.squares) NormalMove(from: from, to: to).uci,
  ].firstWhere((uci) => uci != best && uci != 'a2a3');
}

/// Everything about [_longLine], where the solver is this many points ahead with the best move, and with
/// the next.
_Engine _onLongLine(int best, int next) {
  final engine = _Engine();
  for (final (index, uci) in _longLine.indexed) {
    final before = _longLine.sublist(0, index);
    engine.at(before, [
      (index.isEven ? best : -best, uci),
      if (index.isEven) (next, _other(_advantage, before, uci)),
    ]);
  }
  return engine;
}

void main() {
  group('an advantage', () {
    test('goes on for as long as there is one clear answer', () async {
      final engine = _onLongLine(600, 200)
        ..at(_longLine.sublist(0, 6), [(600, 'c3e4'), (590, 'c3b5')]);
      expect(await _lineOf(_advantage, engine), _longLine.sublist(0, 5));
      expect(engine.asked.map((it) => it.lines), [3, 1, 3, 1, 3, 1, 3]);
      expect(engine.asked.map((it) => it.depth).toSet(), {puzzleDepth});
    });

    test('ends before a move for which another is as good', () async {
      final engine = _onLongLine(600, 200)
        ..at(_longLine.sublist(0, 2), [(500, 'h1h3'), (480, 'g2h3')]);
      expect(await _lineOf(_advantage, engine), ['d1d2']);
    });

    test('ends after five moves', () async {
      final engine = _onLongLine(600, 200);
      expect(await _lineOf(_advantage, engine), _longLine.sublist(0, 9));
      expect(engine.asked, hasLength(9));
    });

    test('has to last', () async {
      final engine = _onLongLine(600, 200)..at(_longLine.sublist(0, 4), [(120, 'g2h3')]);
      expect(await _lineOf(_advantage, engine), isNull);
      final sooner = _onLongLine(600, 200)..at(_longLine.sublist(0, 1), [(-100, 'e3h3')]);
      expect(await _lineOf(_advantage, sooner), isNull);
    });

    test('may not go round in circles', () async {
      const round = ['d1d2', 'e3e5', 'd2d1', 'e5e3', 'd1d2'];
      final engine = _Engine();
      for (final (index, uci) in round.indexed) {
        engine.at(round.sublist(0, index), [
          (index.isEven ? 500 : -500, uci),
          if (index.isEven) (100, 'b2b3'),
        ]);
      }
      expect(await _lineOf(_advantage, engine), isNull);
    });

    test('does not end with the only move there is', () async {
      final engine = _Engine()
        ..at([], [(400, 'a1a7'), (0, 'a1b1')])
        ..at(['a1a7'], [(-400, 'b6b1')])
        ..at(['a1a7', 'b6b1'], [(400, 'h1h2')])
        ..at(['a1a7', 'b6b1', 'h1h2'], [(-400, 'b1f5')])
        ..at(['a1a7', 'b6b1', 'h1h2', 'b1f5'], [(400, 'a7a8'), (390, 'a7b7')]);
      expect(await _lineOf('6k1/5ppp/1q6/8/8/7P/6P1/R6K w - - 0 1', engine, played: 'a1d1'), [
        'a1a7',
      ]);
    });

    test('knows the other moves that win', () async {
      final puzzle = (await _make(_advantage, _onLongLine(600, 401), played: 'a2a3'))!;
      expect(puzzle.line, hasLength(9));
      expect(puzzle.alternatives, [
        for (var index = 0; index < 9; index += 2)
          [move(_other(_advantage, _longLine.sublist(0, index), _longLine[index]))],
      ]);
      expect(puzzle.isOnlyMove, isFalse);
      final only = (await _make(_advantage, _onLongLine(800, 100), played: 'a2a3'))!;
      expect(only.alternatives, everyElement(isEmpty));
      expect(only.isOnlyMove, isTrue);
      // Nothing to accept, and yet not the only good move.
      final close = (await _make(_advantage, _onLongLine(500, 150), played: 'a2a3'))!;
      expect(close.alternatives, everyElement(isEmpty));
      expect(close.isOnlyMove, isFalse);
    });

    test('has to win something if it is not a large one', () async {
      final quiet = _Engine()..at([], [(250, 'd1d2'), (0, 'b2b3')]);
      expect(await _make(_advantage, quiet, played: 'a2a3', after: 50), isNull);
      expect(quiet.asked, hasLength(1));
      final winsPawn = _Engine()
        ..at([], [(250, 'd1d6'), (0, 'b2b3')])
        ..at(['d1d6'], [(-250, 'a7a6')])
        ..at(['d1d6', 'a7a6'], [(250, 'b2b3'), (240, 'b2b4')]);
      final puzzle = await _make(_advantage, winsPawn, played: 'a2a3', after: 50);
      expect(puzzle!.line.single, move('d1d6'));
    });

    test('is no puzzle if the engine no longer thinks that it was missed', () async {
      final engine = _onLongLine(600, 200)..at([], [(600, 'a2a3'), (200, 'd1d2')]);
      // It looks further now, and what was played is best after all.
      final game = gameFrom(_advantage, ['a2a3']);
      final report = GameReport(
        game,
        GameAnalysis(
          limit: const EngineLimit(depth: 16),
          positions: [
            AnalysedPosition(const PawnScore(600), [move('d1d2')]),
            const AnalysedPosition(PawnScore(0)),
          ],
        ),
      );
      expect(await PuzzleMaker(engine.ask).make(game, report, 0), isNull);
    });
  });

  group('a mate', () {
    const reply = ['d8g5', 'g6h7'];
    _Engine mating() => _Engine()
      ..at([], [('#2', 'd8g5'), (0, 'd8d7')])
      ..at(['d8g5'], [('#-1', 'g6h7')])
      ..at(reply, [('#1', 'g5g7'), (40, 'g5h5')]);

    test('goes on to the end, and is looked at once more', () async {
      final engine = mating();
      final puzzle = (await _make(_mate, engine, played: 'a7a6'))!;
      expect(puzzle.line.map((it) => it.uci), [...reply, 'g5g7']);
      expect(puzzle.themes, contains(PuzzleTheme.mateIn2));
      expect(engine.asked.last, (moves: reply.join(' '), lines: 5, depth: 20));
    });

    test('may end in more than one way, if each is a mate at once', () async {
      final engine = mating()..at(reply, [('#1', 'g5g7'), ('#1', 'g5h5')]);
      expect(await _lineOf(_mate, engine), [...reply, 'g5g7']);
    });

    for (final (name, moves, answer) in <(String, List<String>, List<(Object, String)>)>[
      ('another mate takes longer', reply, [('#1', 'g5g7'), ('#2', 'a7a6')]),
      ('another move wins as well', reply, [('#1', 'g5g7'), (450, 'a7a6')]),
      ('it only wins something', reply, [(900, 'g5g7')]),
      ('it is the other side that mates', reply, [('#-1', 'g5g7')]),
      ('the other side gets away', ['d8g5'], [('#2', 'g6h7')]),
      ('it is too long', [], [('#6', 'd8g5'), (0, 'd8d7')]),
    ]) {
      test('is no puzzle if $name', () async {
        expect(await _lineOf(_mate, mating()..at(moves, answer)), isNull);
      });
    }

    test('needs the engine', () {
      final engine = _Engine()..at([], [('#2', 'd8g5'), (0, 'd8d7')]);
      expect(_lineOf(_mate, engine), throwsStateError);
    });
  });

  group('chances', () {
    List<int> missed(Side side, {String best = 'h2h3', List<int>? scores, List<String>? moves}) {
      final game = Game().playAll(
        moves ?? ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'g8f6', 'd2d3', 'f8e7'],
      );
      final count = game.moves.length + 1;
      return missedChances(
        game,
        GameReport(
          game,
          GameAnalysis(
            limit: const EngineLimit(depth: 16),
            positions: [
              for (var i = 0; i < count; i++)
                AnalysedPosition(PawnScore(scores?[i] ?? 0), [move(best)]),
            ],
          ),
        ),
        side,
      );
    }

    test('are missed by one side only, and not in the first moves', () {
      const scores = [500, 0, -500, 0, 500, 0, 500, 0, 0];
      expect(missed(Side.white, scores: scores), [6]);
      expect(missed(Side.black, scores: scores), isEmpty);
      expect(missed(Side.black, scores: const [0, 0, 0, 0, 0, 0, 0, -400, 0]), [7]);
    });

    test('have to be worth it', () {
      expect(missed(Side.white, scores: const [0, 0, 0, 0, 0, 0, 199, 0, 0]), isEmpty);
      expect(missed(Side.white, scores: const [0, 0, 0, 0, 0, 0, 300, 160, 0]), isEmpty);
      // Whether someone has won by ten or by eight does not matter.
      expect(missed(Side.white, scores: const [0, 0, 0, 0, 0, 0, 1000, 800, 0]), isEmpty);
      expect(missed(Side.white, scores: const [0, 0, 0, 0, 0, 0, 300, 100, 0]), [6]);
      expect(
        missed(Side.white, best: 'd2d3', scores: const [0, 0, 0, 0, 0, 0, 300, 0, 0]),
        isEmpty,
      );
    });

    test('do not count while the game repeats itself', () {
      final moves = [...knightsOutAndBack, ...knightsOutAndBack, 'g1h3', 'a7a6', 'e2e4'];
      final scores = [for (var i = 0; i <= moves.length; i++) i.isEven ? 400 : 0];
      // Once a pawn has moved, it is another game.
      expect(missed(Side.white, scores: scores, moves: moves), [10]);
    });

    test('in a real game are few', () {
      final game = readGame(operaGame).game;
      final report = GameReport(game, GameAnalysis.read(operaAnalysis));
      expect(missedChances(game, report, Side.white), isEmpty);
      expect(missedChances(game, report, Side.black), isEmpty);
    });
  });

  test('the quality is lower for what is obvious, and for games played in a hurry', () async {
    Future<double> quality(Map<String, String> tags) async =>
        (await _make(_advantage, _onLongLine(600, 200), played: 'a2a3', tags: tags))!.quality;
    final usual = await quality(const {'TimeControl': '600'});
    expect(usual, inInclusiveRange(45, 99));
    expect(await quality(const {'TimeControl': '60'}), closeTo(usual * 0.75, 0.01));
    expect(await quality(const {'Event': 'Casual rapid game'}), closeTo(usual * 0.75, 0.01));
  });
}
