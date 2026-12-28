import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/own_puzzles/line_themes.dart';
import 'package:rooklab/training/puzzles.dart';

import '../support/chess.dart';

void main() {
  group('a piece that hangs', () {
    /// Whether White's first move in the position [fen] takes one.
    bool hangs(String fen, List<String> line, {ReviewedMove? previous}) => themesOf(
      positionFrom(fen),
      line.map(move).toList(),
      mate: null,
      previous: previous,
    ).contains(PuzzleTheme.hangingPiece);

    /// The same after Black has played [played] in the position [fen].
    bool hangsAfter(String fen, String played, List<String> line) {
      const score = AnalysedPosition(PawnScore(0));
      final game = gameFrom(fen, [played]);
      return hangs(
        game.position.fen,
        line,
        previous: ReviewedMove(
          game.moves.single,
          positionBefore: game.start.position,
          before: score,
          after: score,
        ),
      );
    }

    test('is one that nothing protects', () {
      expect(hangs('6k1/5ppp/8/3n4/8/8/5PPP/3R2K1 w - - 0 1', ['d1d5']), isTrue);
      expect(hangs('6k1/5ppp/4p3/3n4/8/8/5PPP/3R2K1 w - - 0 1', ['d1d5']), isFalse);
    });

    test('is no pawn', () {
      expect(hangs('6k1/5ppp/8/3p4/8/8/5PPP/3R2K1 w - - 0 1', ['d1d5']), isFalse);
    });

    test('is not one that has just taken as much', () {
      expect(hangsAfter('6k1/5ppp/5n2/3N4/8/8/5PPP/3R2K1 b - - 0 1', 'f6d5', ['d1d5']), isFalse);
      expect(hangsAfter('6k1/5ppp/5n2/3P4/8/8/5PPP/3R2K1 b - - 0 1', 'f6d5', ['d1d5']), isTrue);
      expect(hangsAfter('6k1/5ppp/5n2/8/8/8/5PPP/3R2K1 b - - 0 1', 'f6d5', ['d1d5']), isTrue);
    });

    test('is not one whose loss costs the other side more', () {
      // The rook no longer protects the queen.
      const fen = 'r5k1/5ppp/8/3n4/8/8/5PPP/Q2R2K1 w - - 0 1';
      expect(hangs(fen, ['d1d5', 'a8a1', 'd5d1']), isFalse);
      expect(hangs(fen, ['d1d5', 'a8b8', 'a1a7']), isTrue);
    });
  });
}
