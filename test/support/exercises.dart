import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/training/exercise.dart';

import 'app.dart';

extension ExerciseTester on WidgetTester {
  /// The exercise on the screen.
  Exercise get exercise => widget<ExerciseView>(find.byType(ExerciseView)).exercise;

  Future<void> letOtherSideMove() async {
    await pump(const Duration(seconds: 1));
    await pumpAndSettle();
  }

  /// Taps a button like somebody who has read what it says. The second tap of a double tap comes sooner, and does nothing.
  Future<void> pressButton(String label) async {
    await pump(kDoubleTapTimeout);
    await tapAndSettle(find.text(label));
  }

  /// Plays all moves of the user in the [exercise].
  Future<void> solve() async {
    final line = exercise.line;
    for (var i = exercise.isUsersTurn ? 0 : 1; i < line.length; i += 2) {
      final move = line[i] as NormalMove;
      await tapMoves([NormalMove(from: move.from, to: move.to).uci]);
      if (move.promotion case final role?) {
        // The board asks what the pawn becomes, with the queen on the last rank.
        final offset = const [Role.queen, Role.knight, Role.rook, Role.bishop].indexOf(role);
        final up = move.to.rank == Rank.eighth ? -1 : 1;
        await tapAt(centerOf(Square.fromCoords(move.to.file, Rank(move.to.rank + offset * up))));
        await pumpAndSettle();
      }
      await letOtherSideMove();
    }
  }
}
