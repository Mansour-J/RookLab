// What the takes of the film and the pictures of the website have in common.
import 'dart:io';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show NormalMove, Side;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_design.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/training/puzzle_screen.dart' show puzzleRandomProvider;
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

import '../../test/support/app.dart';
import 'camera.dart';
import 'crew.dart';
import 'sets.dart';

/// Morphy's opera game, with some notes.
const operaGame = '''
[Event "A night at the opera"]
[Date "1858.??.??"]
[White "Paul Morphy"]
[Black "Duke Karl / Count Isouard"]
[Result "1-0"]

1. e4 e5 2. Nf3 d6 3. d4 Bg4?! {This gives up the bishop for a knight.} (3... exd4 4. Nxd4 (4. Qxd4 Nc6 5. Bb5) 4... Nf6) 4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 (8. Qxb7 {wins a pawn} Qb4+ {but the queens come off.}) 8... c6 9. Bg5 b5? 10. Nxb5! cxb5 11. Bxb5+ Nbd7 12. O-O-O Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 15. Bxd7+ Nxd7 16. Qb8+!! Nxb8 17. Rd8# 1-0
''';

/// A window on a computer. It is small, because the film has to be readable on a phone.
const window = Size(1400, 760);

/// A game that waits when the hero blunders, as it does after the installation.
const withCoach = <PreferenceKey, Object>{
  PreferenceKey.playSide: 'white',
  PreferenceKey.playTime: '10+0',
};

const asWhite = <PreferenceKey, Object>{
  ...withCoach,
  // The games go as they are written, also where the hero goes wrong.
  PreferenceKey.playPauseAtBlunders: 'off',
};

/// A knight looks at f7, and forgets that the queen looks at it.
const blunder = 'f3g5';

/// Plays until the [blunder] is possible.
Future<void> prepareBlunder(WidgetTester tester, Camera camera) async {
  camera.engineer.speed = 6;
  await startAgainst(tester, const MaiaOpponent(1300));
  await playAgainst(tester, camera, 'e2e4 e7e5 g1f3 b8c6 f1c4 f8c5', films: false);
  // The engine looks at the position before the move too.
  await camera.wait(3);
}

const twoBots = <PreferenceKey, Object>{
  ...asWhite,
  PreferenceKey.playPairing: 'bots',
  PreferenceKey.playSpeed: 'fast',
  PreferenceKey.playWhiteOpponent: 'bots',
  PreferenceKey.playWhiteBot: 'comet',
  PreferenceKey.playWhiteBotRating: '1500',
  PreferenceKey.playBlackOpponent: 'bots',
  PreferenceKey.playBlackBot: 'spark',
  PreferenceKey.playBlackBotRating: '1500',
};

/// Lets [twoBots] play. The real Comet and the real Spark have played this with tool/bot_match.dart.
Future<void> startMatch(WidgetTester tester) async {
  maia.moves.addAll(
    'e2e4 e7e5 f1c4 g8f6 d1f3 f8c5 d2d3 e8h8 c2c3 h7h6 b2b4 c5b6 a2a4 c7c6 f3g3 b6c7 c1h6 g7g6 g3g6 g8h8 g6g7'
        .split(' '),
  );
  await tester.openAt('/play');
  await tester.tapAndSettle(startGameButton);
}

/// Until [count] moves of the game are played.
Future<void> waitForMoves(
  WidgetTester tester,
  Camera camera,
  int count, {
  bool films = false,
}) async {
  while (tester.app.read(playProvider)!.line.moves.length < count) {
    await (films ? camera.roll : camera.wait)(1 / Camera.rate);
  }
}

/// The signs that the film shows.
const shownMarks = [MarkKind.pin, MarkKind.trapped, MarkKind.undefended];

/// How the app writes a move.
String figurine(String san) => san.replaceFirst('N', '♞').replaceFirst('B', '♝');

/// Solves what is on the screen, however many moves that takes.
Future<void> solve(
  WidgetTester tester,
  Camera camera, {
  double think = 0.5,
  bool films = true,
}) async {
  final go = films ? camera.roll : camera.wait;
  var exercise = tester.widget<ExerciseView>(find.byType(ExerciseView)).exercise;
  while (!exercise.isDone) {
    if (exercise.isAnswerDue) {
      await go(0.75);
      exercise = exercise.answer();
    } else {
      await go(think);
      final move = exercise.solution.move;
      if (films) {
        await camera.move(move, pause: 0.2);
      } else {
        await tester.tapMoves([move.uci]);
      }
      exercise = exercise.attempt(move);
    }
  }
}

Future<void> startAgainst(WidgetTester tester, Opponent opponent) async {
  await tester.openAt('/play');
  tester.app
      .read(playProvider.notifier)
      .start(
        GameSetup(opponent: opponent, side: Side.white, timeControl: const TimeControl(10, 0)),
        userName: 'You',
      );
  await tester.pumpAndSettle();
}

/// Plays [moves] of both sides. Those of the other side come from the opponent.
Future<void> playAgainst(
  WidgetTester tester,
  Camera camera,
  String moves, {
  bool films = true,
}) async {
  final all = moves.split(' ');
  final answers = [for (var i = 1; i < all.length; i += 2) all[i]];
  maia.moves.addAll(answers);
  classics.moves.addAll(answers);
  final go = films ? camera.roll : camera.wait;
  int played() => tester.app.read(playProvider)!.line.moves.length;
  for (var i = 0; i < all.length; i += 2) {
    await go(0.5);
    final before = played();
    final move = NormalMove.fromUci(all[i]);
    if (films) {
      camera.mark('move${before + 1}');
      await camera.move(move);
    } else {
      await tester.tapMoves([all[i]]);
    }
    while (i + 1 < all.length && played() < before + 2) {
      await go(1 / 60);
    }
    await go(0.3);
  }
}

/// Changes what the board looks like.
Future<void> showDesign(WidgetTester tester, BoardDesign board, PieceDesign pieces) async {
  await tester.runAsync(() async {
    await tester.app.read(boardDesignProvider.notifier).select(board);
    await tester.app.read(pieceDesignProvider.notifier).select(pieces);
  });
  for (var tries = 0; tries < 3; tries++) {
    await tester.pump();
    // Decoding takes real time.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
  }
}

/// Loads the pictures of a [board] before it is shown. That takes real time, and until they are there a board
/// has two plain colours.
Future<void> _load(WidgetTester tester, BoardDesign board) => tester.runAsync(() async {
  final context = tester.element(find.byType(Scaffold).first);
  for (final asset in board.squareImages.union(board.borderImages)) {
    await precacheImage(AssetImage(asset), context);
    // The one for small boards.
    await precacheImage(ResizeImage(AssetImage(asset), width: 256), context);
  }
});

/// What the hero has done in the last two months.
Future<void> trainForWeeks(WidgetTester tester) async {
  final app = tester.app;
  final training = app.read(trainingProvider.notifier);
  final puzzles = await tester.runAsync(() => app.read(puzzlesProvider.future));
  final random = math.Random(4);
  final now = filmTime;
  for (var day = 60; day > 0; day--) {
    filmTime = now.subtract(Duration(days: day));
    for (var count = random.nextInt(5); count > 0; count--) {
      final rating = app.read(trainingProvider).puzzleRating;
      final fitting = puzzles!.where((it) => (it.rating - rating).abs() < 120).toList();
      final puzzle = fitting[random.nextInt(fitting.length)];
      training.finishPuzzle(puzzle, isSolved: random.nextInt(100) < 62);
    }
  }
  filmTime = now;
  for (final line in ['e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4', 'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O']) {
    training.addOpening(OpeningLine(Side.white, line));
    final review = app
        .read(trainingProvider)
        .reviews(TrainingKind.opening)
        .firstWhere((it) => it.level == 0);
    filmTime = now.subtract(const Duration(days: 5));
    training.finishReview(TrainingKind.opening, review, isSolved: true);
    filmTime = now;
  }
  training
    ..refresh()
    ..finishTrap(Trap.legal, isSolved: true)
    ..finishTrap(Trap.friedLiver, isSolved: true)
    ..finishTrap(Trap.blackburne, isSolved: true);
  for (final (kind, score) in [(RunKind.streak, 21), (RunKind.storm, 24)]) {
    app.read(runsProvider.notifier).save((
      id: 'best-${kind.name}',
      kind: kind,
      score: score,
      highest: 1700,
      moves: 60,
      errors: 2,
      bestCombo: 18,
      time: null,
      startedAt: now.subtract(const Duration(days: 3)),
      open: null,
    ));
  }
  await tester.pumpAndSettle();
}

/// The names in the environment, if only some of the scenes are wanted: TAKES=maia,bots.
final _wanted = Platform.environment['TAKES']?.split(',');

/// Starts the app on a [screen], as it is after the installation except for [preferences], and does
/// something with it. With [only], the puzzle with this name is the next one.
void act(
  String name,
  Future<void> Function(WidgetTester tester, Camera camera) scene, {
  Size screen = Screens.phone,
  Map<PreferenceKey, Object> preferences = const {},
  int seed = 1,
  String? only,
}) => testWidgets(name, skip: !(_wanted?.contains(name) ?? true), (tester) async {
  // Tests draw black outlines instead.
  debugDisableShadows = false;
  if (screen == window) debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  storePreferences({
    for (final MapEntry(:key, :value) in preferences.entries) key.storageKey: value,
  });
  await tester.startApp(
    screen: screen,
    onBoard: false,
    overrides: [
      clockProvider.overrideWithValue(() => filmTime),
      puzzleRandomProvider.overrideWithValue(math.Random(seed)),
      if (only != null)
        puzzleSourceProvider.overrideWith(
          (ref) => PuzzlesInMemory(
            () async => [...(await ref.read(puzzlesProvider.future)).where((it) => it.id == only)],
          ),
        ),
    ],
  );
  await _load(tester, tester.app.read(boardDesignProvider));
  await scene(tester, Camera(tester, name));
  // The clock of a game would tick on.
  tester.app.read(playProvider.notifier).close();
  debugDisableShadows = true;
  debugDefaultTargetPlatformOverride = null;
});

/// Goes on to the next exercise, if that does not come by itself.
Future<void> goOn(WidgetTester tester, Camera camera) async {
  final before = tester.widget<ExerciseView>(find.byType(ExerciseView)).key;
  final next = find.widgetWithText(FilledButton, 'Next puzzle');
  final other = find.widgetWithText(FilledButton, 'Next');
  for (final button in [next, other]) {
    if (button.hitTestable().evaluate().isEmpty) continue;
    await camera.tap(button.hitTestable().first);
    await camera.settle(most: 0.8);
    return;
  }
  for (var tries = 0; tries < 120; tries++) {
    await camera.roll(1 / Camera.rate);
    final now = find.byType(ExerciseView).evaluate().firstOrNull?.widget;
    if (now is! ExerciseView || now.key != before || !now.exercise.isDone && tries > 80) return;
  }
}

/// Everything that somebody has who trains on most days: analysed games, two sets, openings and traps.
Future<void> keepEverything(WidgetTester tester) async {
  connect();
  tester.keep(filmGames.take(12));
  await trainForWeeks(tester);
  await keepWoodpecker(tester);
  await keepSpaced(tester);
}

/// Films what happens.
void take(
  String name,
  Future<void> Function(WidgetTester tester, Camera camera) scene, {
  Size screen = Screens.phone,
  Map<PreferenceKey, Object> preferences = const {},
  int seed = 1,
  String? only,
}) => act(
  name,
  (tester, camera) async {
    await scene(tester, camera);
    camera.cut();
  },
  screen: screen,
  preferences: preferences,
  seed: seed,
  only: only,
);
