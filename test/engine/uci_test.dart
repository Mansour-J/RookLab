import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/engine/uci.dart';

import '../support/chess.dart';

void main() {
  test('reads what Stockfish says about a line', () {
    final (:depth, :rank, :line) = readInfo(
      'info depth 18 seldepth 26 multipv 2 score cp 31 nodes 1642311 nps 3421481 hashfull 402 '
      'tbhits 0 time 480 pv d2d4 g8f6 e7e8q',
      Side.white,
    )!;
    expect(depth, 18);
    expect(rank, 2);
    expect(line.score, const PawnScore(31));
    expect(line.moves, [move('d2d4'), move('g8f6'), move('e7e8q')]);
  });

  test('reads what other engines write a little differently', () {
    final (:depth, :rank, :line) = readInfo(
      ' info depth  7 time   12 score cp   -5  pv e2e4  e7e5 ',
      Side.white,
    )!;
    expect((depth, rank), (7, 1));
    expect(line.score, const PawnScore(-5));
    expect(line.moves, [move('e2e4'), move('e7e5')]);
  });

  test('sees every score from the side of White', () {
    Score scoreOf(String score, Side turn) =>
        readInfo('info depth 1 score $score pv e2e4', turn)!.line.score;
    expect(scoreOf('cp 50', Side.black), const PawnScore(-50));
    expect(scoreOf('mate 3', Side.white), const MateScore(Side.white, 3));
    expect(scoreOf('mate 3', Side.black), const MateScore(Side.black, 3));
    expect(scoreOf('mate -2', Side.white), const MateScore(Side.black, 2));
    expect(scoreOf('mate -2', Side.black), const MateScore(Side.white, 2));
  });

  test('leaves out everything else', () {
    for (final text in [
      '',
      'bestmove e2e4',
      'readyok',
      'info string Using 8 threads',
      'info depth 20 currmove e2e4 currmovenumber 1',
      'info depth 0 score cp 0',
      'info depth 9 score cp 31 lowerbound nodes 1 pv e2e4',
      'info depth 9 score cp 31 upperbound nodes 1 pv e2e4',
      'info depth 9 score cp',
      'info depth 9 score cp x pv e2e4',
      'info depth 9 score cp 5 pv',
      'info score cp 5 pv e2e4',
    ]) {
      expect(readInfo(text, Side.white), isNull, reason: text);
    }
  });

  test('takes what comes from a tablebase as certain', () {
    // A few half-moves away from the position that is in there.
    expect(const PawnScore(19993).winner, Side.white);
    expect(const PawnScore(-20000).winner, Side.black);
    expect(const MateScore(Side.black, 5).winner, Side.black);
    // Stockfish would win this too, but only thinks so.
    expect(const PawnScore(9800).winner, isNull);
    expect(const PawnScore(0).winner, isNull);
    expect(const PawnScore(19993).winningChances, closeTo(1, 0.0001));
  });

  test('turns scores into winning chances', () {
    expect(const PawnScore(0).winningChances, 0.5);
    expect(const PawnScore(100).winningChances, closeTo(0.59, 0.01));
    expect(const PawnScore(-10000).winningChances, closeTo(0, 0.01));
    expect(const MateScore(Side.black, 5).winningChances, 0);
  });

  test('reads what can be set about an engine', () {
    final hash = UciOption.read('option name Hash type spin default 16 min 1 max 33554432')!;
    expect((hash.name, hash.fallback, hash.min, hash.max), ('Hash', '16', 1, 33554432));
    expect([hash.fit(0), hash.fit(64), hash.fit(1 << 40)], [1, 64, 33554432]);

    // With spaces, without a value, and with several to choose from.
    expect(UciOption.read('option name Clear Hash type button')!.name, 'Clear Hash');
    final path = UciOption.read('option name SyzygyPath type string default <empty>')!;
    expect((path.name, path.fallback, path.fit(5)), ('SyzygyPath', '<empty>', 5));
    final style = UciOption.read('option name Style type combo default Solid var Solid var Wild')!;
    expect((style.name, style.fallback), ('Style', 'Solid'));
    expect(UciOption.read('option name Nothing type string default ')!.fallback, isEmpty);

    for (final text in ['', 'option', 'option name Hash', 'id name Stockfish 19']) {
      expect(UciOption.read(text), isNull, reason: text);
    }
  });

  test('reads what an engine calls itself', () {
    expect(readEngineName('id name Stockfish 19'), 'Stockfish 19');
    expect(readEngineName('id author the Stockfish developers'), isNull);
  });
}
