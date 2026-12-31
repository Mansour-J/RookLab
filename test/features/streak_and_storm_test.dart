import 'dart:io';

import 'package:dartchess/dartchess.dart' show Side, Square;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/run_result.dart';
import 'package:rooklab/features/training/streak_controller.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

import '../support/app.dart';
import '../support/downloads.dart';
import '../support/exercises.dart';
import '../support/own_puzzles.dart';
import '../support/puzzles.dart';

/// The time on the device. It only passes when a test says so.
late DateTime _now;

extension on WidgetTester {
  Future<void> startWith(List<Puzzle> puzzles, {Size screen = Screens.phone}) async {
    await startApp(
      screen: screen,
      onBoard: false,
      overrides: [
        clockProvider.overrideWithValue(() => _now),
        puzzleSourceProvider.overrideWithValue(PuzzlesInMemory(() async => puzzles)),
      ],
    );
    await beKnown();
  }

  /// Whoever has done nothing yet is asked where to start instead, and nothing leads to these two from there.
  Future<void> beKnown() async {
    container().read(playersProvider.notifier).see(GameSite.lichess, 'ada');
    await pumpAndSettle();
  }

  /// Lets the timers of the app run.
  Future<void> wait([Duration duration = const Duration(seconds: 1)]) async {
    await pump(duration);
    await pumpAndSettle();
  }

  Future<void> open(String name) async {
    await tapAndSettle(find.text(name));
    await wait();
  }

  Future<void> play(String move) async {
    await tapMoves([move]);
    await wait();
  }

  /// Lets [seconds] pass on the clock of the device.
  Future<void> pass(int seconds) async {
    _now = _now.add(Duration(seconds: seconds));
    await wait();
  }

  Future<void> goBack() async {
    await binding.handlePopRoute();
    await pumpAndSettle();
  }

  /// What the summary says about [label].
  String numberOf(String label) {
    final row = find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
    return widget<Text>(find.descendant(of: row, matching: find.byType(Text)).last).data!;
  }
}

class _PuzzlesAt extends FakeDownloads {
  _PuzzlesAt(this._path, super.existing);

  final String _path;

  @override
  File? find(Download download) => super.find(download) == null ? null : File(_path);
}

List<Puzzle> _puzzles(int count) => [for (var i = 0; i < count; i++) shortPuzzle('$i')];

const _solution = 'd1d8';
const _wrong = 'd1d7';

void main() {
  setUp(() => _now = DateTime(2026, 1, 1, 12));

  group('storm', () {
    testWidgets('goes from puzzle to puzzle until the time is up', (tester) async {
      await tester.startWith(_puzzles(60));
      expect(find.text('Not played yet'), findsNWidgets(2));
      await tester.open('Storm');
      expect(find.text('3:00'), findsOneWidget);
      await tester.pass(60);
      expect(find.text('3:00'), findsOneWidget, reason: 'nobody has moved yet');

      await tester.play(_solution);
      await tester.pass(10);
      expect(find.text('2:50'), findsOneWidget);
      await tester.play(_wrong);
      expect(find.text('2:40'), findsOneWidget);
      expect(find.text('Not the move: 10 seconds less'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.play(_solution);
      }
      expect(find.text('5 in a row'), findsOneWidget);
      expect(find.text('Right! 3 seconds more'), findsOneWidget);
      expect(find.text('2:43'), findsOneWidget);

      await tester.pass(162);
      expect(find.text('0:01'), findsOneWidget);
      await tester.pass(1);
      expect(find.text('The time is up'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(find.text('Your first score to beat'), findsOneWidget);
      expect(tester.numberOf('Right moves'), '86%');
      expect(tester.numberOf('Moves'), '7');
      expect(tester.numberOf('Most right moves in a row'), '5');
      expect(tester.numberOf('Hardest puzzle solved'), '1000');
      expect(tester.numberOf('Time'), '173 s');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a move after the time is up does not count', (tester) async {
      await tester.startWith(_puzzles(60));
      await tester.open('Storm');
      await tester.play(_solution);
      // The device was busy, so nobody has seen yet that the time is up.
      _now = _now.add(const Duration(minutes: 4));
      await tester.tapAt(tester.centerOf(Square.d1));
      await tester.tapAt(tester.centerOf(Square.d8));
      await tester.wait();
      expect(find.text('The time is up'), findsOneWidget);
      expect(find.text('1'), findsWidgets);
      expect(tester.numberOf('Moves'), '1');
    });

    testWidgets('the clock does not stop while the app is hidden', (tester) async {
      await tester.startWith(_puzzles(60));
      await tester.open('Storm');
      await tester.play(_solution);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      _now = _now.add(const Duration(hours: 1));
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.text('The time is up'), findsOneWidget);
      expect(tester.numberOf('Time'), '180 s');
    });

    testWidgets('ends when there are no puzzles left', (tester) async {
      await tester.startWith(_puzzles(2));
      await tester.open('Storm');
      await tester.play(_solution);
      await tester.play(_solution);
      expect(find.text('You have had all the puzzles there are'), findsOneWidget);
      expect(find.text('puzzles solved'), findsOneWidget);
      expect(find.text('Worth another look'), findsNothing);
      await tester.pressButton('Play again');
      await tester.wait();
      expect(find.text('3:00'), findsOneWidget);
    });

    testWidgets('says so when there are no puzzles at all', (tester) async {
      await tester.startWith([]);
      await tester.open('Storm');
      expect(find.text('There are no puzzles for this.'), findsOneWidget);
      await tester.goBack();
      expect(find.byType(TrainingScreen), findsOneWidget);
    });

    testWidgets('is for one side, whichever has puzzles', (tester) async {
      await tester.startWith([for (var i = 0; i < 9; i++) shortPuzzle('$i', side: Side.black)]);
      await tester.open('Storm');
      expect(tester.orientation, Side.black);
      await tester.play('d8d1');
      expect(find.text('1 in a row'), findsOneWidget);
    });

    testWidgets('asks before it is left, and then keeps the score', (tester) async {
      await tester.startWith(_puzzles(60));
      await tester.open('Storm');
      await tester.goBack();
      expect(find.byType(TrainingScreen), findsOneWidget, reason: 'nothing has happened yet');

      await tester.open('Storm');
      await tester.play(_solution);
      await tester.goBack();
      expect(find.text('End this run?'), findsOneWidget);
      await tester.tapAndSettle(find.text('Keep playing'));
      await tester.play(_solution);
      await tester.tapAndSettle(find.byTooltip('Stop training'));
      await tester.tapAndSettle(find.text('End the run').last);
      expect(find.text('You ended the run'), findsOneWidget);
      expect(tester.numberOf('Moves'), '2');
      await tester.goBack();
      expect(find.text('Your best: 2'), findsOneWidget);

      await tester.open('Storm');
      expect(find.text('3:00'), findsOneWidget, reason: 'this is a new run');
    });

    testWidgets('stops asking when the time is up', (tester) async {
      await tester.startWith(_puzzles(60));
      await tester.open('Storm');
      await tester.play(_solution);
      await tester.goBack();
      await tester.pass(200);
      expect(find.text('End this run?'), findsNothing);
      expect(find.text('The time is up'), findsOneWidget);
    });

    testWidgets('keeps the score when the app is closed in the middle', (tester) async {
      await tester.startWith(_puzzles(60));
      await tester.open('Storm');
      await tester.play(_solution);
      await tester.play(_solution);
      await tester.startWith(_puzzles(60));
      expect(find.text('Your best: 2'), findsOneWidget);
    });

    testWidgets('tells whether it was the best run', (tester) async {
      await tester.startWith(_puzzles(60));
      Future<void> run(int score) async {
        for (var i = 0; i < score; i++) {
          await tester.play(_solution);
        }
        await tester.pass(300);
      }

      await tester.open('Storm');
      await run(2);
      await tester.pressButton('Play again');
      await tester.wait();
      await run(3);
      expect(find.text('A new best! It was 2 before.'), findsOneWidget);
      await tester.pressButton('Play again');
      await tester.wait();
      await run(1);
      expect(find.text('Your best: 3'), findsOneWidget);
    });

    testWidgets('shows the puzzles that were missed again', (tester) async {
      await tester.startWith(_puzzles(60), screen: Screens.desktop);
      await tester.open('Storm');
      await tester.play(_solution);
      await tester.play(_wrong);
      await tester.pass(300);
      await tester.ensureVisible(find.text('Missed after 0 s'));
      await tester.pressButton('Missed after 0 s');
      await tester.wait();
      expect(find.byType(ExerciseView), findsOneWidget);
      expect(find.text('Puzzle 1 of 2'), findsOneWidget);
      await tester.tapAndSettle(find.text('Hint'));
      await tester.tapAndSettle(find.text('Show the move'));
      expect(find.text('That is how it goes.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Next puzzle'));
      await tester.wait();
      expect(find.text('Not finished'), findsOneWidget);
      await tester.goBack();
      expect(find.byType(RunResult), findsOneWidget);
      expect(find.byType(ExerciseView), findsNothing);
    });
  });

  group('streak', () {
    testWidgets('ends with the first wrong move, and shows the right one', (tester) async {
      await tester.startWith(_puzzles(60));
      await tester.open('Streak');
      await tester.play(_solution);
      await tester.play(_solution);
      await tester.play(_wrong);
      expect(find.text('The streak ends at 2.'), findsOneWidget);
      expect(find.textContaining('is not the move. It was'), findsOneWidget);
      expect(find.byType(ExerciseLayout), findsOneWidget, reason: 'there is time to look');
      await tester.tapAndSettle(find.text('See the result'));
      expect(find.text('A wrong move ended the streak'), findsOneWidget);
      expect(tester.numberOf('Moves'), '3');
      expect(tester.numberOf('Skip'), 'Not used');
      expect(find.text('This one ended the streak'), findsOneWidget);
      await tester.pressButton('New streak');
      await tester.wait();
      expect(find.text('0'), findsOneWidget);
      expect(find.text('Skip this move'), findsOneWidget);
    });

    testWidgets('skips one move, once', (tester) async {
      await tester.startWith([for (var i = 0; i < 9; i++) longPuzzle('$i')]);
      await tester.open('Streak');
      await tester.tapAndSettle(find.text('Skip this move'));
      await tester.wait();
      expect(find.text('0'), findsOneWidget, reason: 'the puzzle goes on');
      await tester.tap(find.text('Skip used'), warnIfMissed: false);
      await tester.wait();
      expect(find.text('0'), findsOneWidget);
      await tester.play(_solution);
      await tester.wait();
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Skip used'), findsOneWidget);
    });

    testWidgets('skips as soon as there is a move to skip', (tester) async {
      await tester.startWith([for (var i = 0; i < 9; i++) longPuzzle('$i')]);
      await tester.open('Streak');
      await tester.tapMoves(['h2h3']);
      await tester.tap(find.text('Skip this move'));
      await tester.pump();
      expect(find.text('Skip this move'), findsOneWidget, reason: 'the other side has not moved');
      await tester.wait();
      expect(find.text('Skip used'), findsOneWidget);
    });

    testWidgets('waits for the user, also when the app is closed', (tester) async {
      await tester.startWith(_puzzles(60));
      await tester.open('Streak');
      await tester.play(_solution);
      await tester.pressButton('Skip this move');
      await tester.wait();
      await tester.goBack();
      expect(find.text('Go on at 2'), findsOneWidget);
      await tester.open('Streak');
      expect(find.text('2'), findsOneWidget);

      await tester.startWith(_puzzles(60));
      expect(find.text('Go on at 2'), findsOneWidget);
      await tester.open('Streak');
      expect(find.text('Skip used'), findsOneWidget);
      await tester.play(_solution);
      expect(find.text('3'), findsOneWidget);
      await tester.play(_wrong);
      await tester.goBack();
      expect(find.text('Your best: 3'), findsOneWidget);

      await tester.open('Streak');
      expect(find.text('0'), findsOneWidget);
      await tester.goBack();
      expect(find.text('Your best: 3'), findsOneWidget, reason: 'the new one has not begun');
    });

    testWidgets('goes on with a puzzle from a database that was downloaded', (tester) async {
      final folder = Directory.systemTemp.createTempSync('rooklab-test');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = '${folder.path}/puzzles.db';
      writePuzzleFile(
        path,
        [
          for (var i = 0; i < 60; i++)
            (id: 'file$i', rating: 1000, themes: {'mateIn1', 'someNewTheme'}),
        ],
        fen: '6k1/5ppp/8/8/8/8/r4PPP/3R2K1 b - - 0 1',
        moves: 'a2b2 d1d8',
      );
      storePreferences({'training.puzzleCollection': 'small'});
      Future<void> start(Set<Download> downloads) async {
        await tester.startApp(
          onBoard: false,
          downloads: _PuzzlesAt(path, downloads),
          overrides: [clockProvider.overrideWithValue(() => _now)],
        );
        await tester.beKnown();
      }

      Puzzle current() => tester.container().read(streakProvider).run!.puzzle;

      await start({Download.puzzles100k});
      await tester.open('Streak');
      await tester.play(_solution);
      final puzzle = current();
      expect(puzzle.id, startsWith('file'));

      // The database is gone, but not the puzzle that was next.
      await start({});
      expect(find.text('Go on at 1'), findsOneWidget);
      await tester.open('Streak');
      expect(current().id, puzzle.id);
      expect(current().themes, {PuzzleTheme.mateIn1});
      await tester.play(_solution);
      expect(tester.container().read(streakProvider).run!.score, 2);
      expect(current().id, isNot(startsWith('file')));
    });

    testWidgets('begins again if what was kept cannot be read', (tester) async {
      await tester.startWith(_puzzles(60));
      await tester.open('Streak');
      await tester.play(_solution);
      database.execute("UPDATE runs SET open = 'nonsense'");
      await tester.startWith(_puzzles(60));
      await tester.open('Streak');
      expect(tester.takeException(), isNotNull, reason: 'somebody should hear about it');
      expect(find.text('0'), findsOneWidget);
    });

    testWidgets('ends when there are no puzzles left', (tester) async {
      await tester.startWith(_puzzles(2));
      await tester.open('Streak');
      await tester.play(_solution);
      await tester.play(_solution);
      expect(find.text('You have had all the puzzles there are'), findsOneWidget);
      expect(find.text('Worth another look'), findsNothing);
      await tester.goBack();
      expect(find.text('Your best: 2'), findsOneWidget);
    });

    testWidgets('says so when there are no puzzles at all', (tester) async {
      await tester.startWith([]);
      await tester.open('Streak');
      expect(find.text('There are no puzzles for this.'), findsOneWidget);
    });
  });
}
