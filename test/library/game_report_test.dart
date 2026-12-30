import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';

import '../support/chess.dart';

/// A position with this [score] for White, in which the [best] moves are such as `e2e4 e7e5`.
AnalysedPosition _at(Object score, [String best = '']) =>
    AnalysedPosition(score is Score ? score : PawnScore(score as int), [
      for (final uci in best.split(' '))
        if (uci.isNotEmpty) move(uci),
    ]);

GameReport _report(Game game, List<AnalysedPosition> positions) =>
    GameReport(game, GameAnalysis(limit: const EngineLimit(depth: 16), positions: positions));

void main() {
  test('judges moves by the winning chances they give away', () {
    final game = Game().playAll(['e2e4', 'e7e5', 'f2f4', 'd8h4', 'e1e2']);
    final report = _report(game, [
      _at(30, 'e2e4'),
      _at(30, 'c7c5'),
      _at(40, 'g1f3'),
      // 0.54 to 0.48.
      _at(-20, 'e5f4'),
      _at(10, 'g2g3'),
      _at(const MateScore(Side.black, 1), 'h4e4'),
    ]);
    expect(report.moves.map((move) => move.judgement), [
      null,
      null,
      Judgement.inaccuracy,
      null,
      Judgement.blunder,
    ]);
    expect(report.moves.first.isBest, isTrue);
    expect(report.moves[1].isBest, isFalse);
    expect(report.keyMoments().map((move) => move.node.san), ['Ke2']);
    expect(report.keyMoments(Side.black), isEmpty);
    expect(report[Side.white].count(Judgement.blunder), 1);
    expect(report[Side.white].count(Judgement.mistake), 0);
    expect(report[Side.white].bestMoves, 1);
  });

  test('writes the scores for other programs, but none after a checkmate', () {
    final game = Game().playAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
    final report = _report(game, [
      _at(20),
      _at(-35),
      _at(-40),
      _at(const MateScore(Side.black, 1), 'd8h4'),
      _at(const MateScore(Side.black, 0)),
    ]);
    final comments = [
      for (final node in report.annotate(game, writeScores: true).toEnd().moves) node.comments,
    ];
    expect(comments, [
      ['[%eval -0.35,16]'],
      ['[%eval -0.40,16]'],
      ['[%eval #-1,16]'],
      isEmpty,
    ]);
  });

  test('a pawn counts for less when the game is decided', () {
    final game = Game().playAll(['e2e4', 'e7e5']);
    expect(_report(game, [_at(0), _at(-150), _at(-150)]).moves.first.judgement, Judgement.mistake);
    expect(_report(game, [_at(900), _at(750), _at(750)]).moves.first.judgement, isNull);
  });

  test('the choice of the engine is never wrong', () {
    // One move deeper, the engine thinks less of it.
    final report = _report(Game().play(move('e2e4')), [_at(100, 'e2e4'), _at(-100)]);
    expect(report.moves.single.judgement, isNull);
    expect(report.moves.single.centipawnLoss, 0);
    expect(report.moves.single.accuracy, 100);
  });

  test('recognises castling as the choice of the engine', () {
    final game = gameFrom('4k3/8/8/8/8/8/8/4K2R w K - 0 1', ['e1g1']);
    expect(_report(game, [_at(500, 'e1h1'), _at(400)]).moves.single.isBest, isTrue);
  });

  test('finds chances that were missed', () {
    final game = Game().playAll(['e2e4', 'e7e5', 'g1f3', 'b8c6']);
    // Black goes wrong, White lets it pass, and Black does nothing special.
    final report = _report(game, [_at(20), _at(20), _at(300), _at(20), _at(20)]);
    expect(report.moves.map((move) => move.isMissedChance), [false, false, true, false]);
    expect(report[Side.white].missedChances, 1);
    expect(report[Side.black].missedChances, 0);

    final mate = _report(Game().play(move('e2e4')), [
      _at(const MateScore(Side.white, 2)),
      _at(100),
    ]);
    expect(mate.moves.single.isMissedChance, isTrue);
    // A slower mate is still a mate.
    final slower = _report(Game().play(move('e2e4')), [
      _at(const MateScore(Side.white, 2)),
      _at(const MateScore(Side.white, 6)),
    ]);
    expect(slower.moves.single.isMissedChance, isFalse);
    expect(slower.moves.single.judgement, isNull);
  });

  test('averages the loss of each side', () {
    final game = Game().playAll(['e2e4', 'e7e5', 'g1f3', 'b8c6']);
    // White loses 30 and gains 10, Black loses 20 and then a decided game.
    final report = _report(game, [
      _at(20),
      _at(-10),
      _at(10),
      _at(20),
      _at(const MateScore(Side.white, 3)),
    ]);
    expect(report[Side.white].averageLoss, 15);
    expect(report[Side.black].averageLoss, 500);
  });

  test('the accuracy is 100 for perfect play, and low for bad play', () {
    final game = Game().playAll(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6']);
    final perfect = _report(game, [for (var i = 0; i < 7; i++) _at(20)]);
    expect(perfect[Side.white].accuracy, closeTo(100, 0.01));
    final oneSided = _report(game, [
      _at(20),
      _at(20),
      _at(400),
      _at(400),
      _at(700),
      _at(700),
      _at(900),
    ]);
    expect(oneSided[Side.white].accuracy, closeTo(100, 0.01));
    expect(oneSided[Side.black].accuracy, inInclusiveRange(20, 70));
  });

  test('the accuracy of a move follows the formula of Lichess', () {
    // From 50 to 40 percent: 103.1668 · e^(−0.4354) − 3.1669 + 1 = 64.58.
    final score = PawnScore((-(0.4054651 / 0.00368208)).round());
    final report = _report(Game().play(move('e2e4')), [_at(0), _at(score)]);
    expect(report.moves.single.accuracy, closeTo(64.58, 0.1));
  });

  test('copes with a game without moves for one side, or for both', () {
    expect(_report(Game(), [_at(20)])[Side.white].accuracy, isNull);
    final report = _report(Game().play(move('e2e4')), [_at(20), _at(20)]);
    expect(report[Side.black].accuracy, isNull);
    expect(report[Side.black].averageLoss, isNull);
  });

  test('does not take the analysis of another game', () {
    expect(() => _report(Game().play(move('e2e4')), [_at(20)]), throwsArgumentError);
  });

  test('writes its signs and the best moves into the game', () {
    final game = readGame(
      '[White "A"]\n\n1. e4 {mine} e5! 2. f4!? (2. Nf3 Nc6) (2. d4) Qh4+ 3. Ke2 *',
    ).game;
    final annotated = _report(game, [
      _at(30, 'e2e4'),
      _at(30, 'c7c5'),
      _at(40, 'g1f3 b8c6 f1b5'),
      _at(-20, 'e5f4'),
      _at(10, 'g2g3 h4e7'),
      _at(const MateScore(Side.black, 1), 'h4e4'),
    ]).annotate(game);
    // Nf3 is there already.
    expect(annotated.tree, 'e4 e5 f4 (Nf3 Nc6) (d4) Qh4+ Ke2 (g3 Qe7)');
    final line = annotated.toEnd().moves;
    expect(line.map((node) => node.glyphs), [
      <int>[],
      [1],
      [6],
      <int>[],
      [4],
    ]);
    expect(line.first.comments, ['mine']);
    expect(annotated.tags, {'White': 'A'});
    // It is still a game that can be written down.
    expect(readGame(writePgn(annotated)).game.tree, annotated.tree);
  });

  test('an analysis can be written and read', () {
    final analysis = GameAnalysis(
      limit: const EngineLimit(depth: 18),
      positions: [
        _at(35, 'e2e4 e7e5'),
        _at(-1520),
        _at(const MateScore(Side.white, 3), 'a7a8q'),
        _at(const MateScore(Side.black, 0)),
      ],
    );
    final copy = GameAnalysis.read(analysis.write());
    expect(copy.limit, const EngineLimit(depth: 18));
    expect(copy.positions.map((it) => it.score), analysis.positions.map((it) => it.score));
    expect(copy.positions.map((it) => it.line), analysis.positions.map((it) => it.line));
    expect(() => GameAnalysis.read('{"version": 2}'), throwsFormatException);
  });
}
