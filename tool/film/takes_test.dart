// Films the app for the website. README.md says how.
import 'dart:io';

import 'package:chessground/chessground.dart' show ChessboardEditor;
import 'package:dartchess/dartchess.dart' show NormalMove, Square;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_design.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/free_books.dart';
import 'package:rooklab/features/games/evaluation_chart.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/openings/book_moves.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/training/storm_controller.dart';
import 'package:rooklab/features/training/streak_controller.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';
import 'package:rooklab/storage/preferences.dart';

import '../../test/flutter_test_config.dart';
import '../../test/support/app.dart';
import 'camera.dart';
import 'crew.dart';
import 'scenes.dart';

void main() {
  setUpAll(() => testExecutable(() {}));

  take('games', (tester, camera) async {
    web.pages['https://lichess.org/api/games/user/'] = filmGames
        .map((game) => game.online)
        .take(40)
        .join('\n');
    await tester.openAt('/games');
    await camera.roll(0.4);
    await camera.tap(find.text('Add a player'));
    await camera.settle();
    camera.mark('type');
    await camera.type(hero);
    await camera.roll(0.2);
    camera.mark('show');
    await camera.tap(find.text('Show the player'));
    await camera.settle();
    camera.mark('games');
    await camera.roll(0.6);
    await camera.drag([const Offset(206, 700), const Offset(206, 330)], seconds: 0.5);
    await camera.settle();
    await camera.roll(1);
  });

  take('report', screen: Screens.tabletSideways, (tester, camera) async {
    web.pages['https://lichess.org/api/games/user/'] = filmGames
        .map((game) => game.online)
        .take(40)
        .join('\n');
    tester.keep(filmGames.skip(1));
    await tester.openAt('/games/players/lichess/$hero');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pumpAndSettle();
    await camera.roll(0.5);
    camera.mark('open');
    await camera.tap(find.text('PawnStormPete').first);
    await camera.roll(2.6);
    camera.mark('chart');
    final chart = tester.getRect(find.byType(EvaluationChart));
    Offset at(int ply) => Offset(chart.left + chart.width * ply / 38, chart.center.dy);
    await camera.drag([at(2), at(20), at(35)], seconds: 1.8);
    await camera.settle();
    await camera.roll(0.6);
    camera.mark('why');
    await camera.tap(find.widgetWithText(Tab, 'Why?'));
    await camera.settle();
    await camera.roll(3);
  });

  take('practice', (tester, camera) async {
    final [id, ...] = tester.keep(filmGames);
    await tester.openAt('/games/$id');
    tester.app.read(reportProvider(id).notifier).startPractice();
    await tester.pumpAndSettle();
    for (var solved = 0; solved < 2; solved++) {
      await tester.tapMoves(['e2c4']);
      await tester.tapAndSettle(find.text('Next'));
    }
    await camera.wait(0.5);
    await camera.roll(1.2);
    camera.mark('move');
    await camera.dragPiece(NormalMove.fromUci('e2c4'), seconds: 0.7);
    camera.mark('found');
    await camera.settle();
    await camera.roll(2);
  });

  take('insights', (tester, camera) async {
    tester.keep(filmGames);
    await tester.openAt('/games/insights');
    await camera.roll(1);
    camera.mark('scroll');
    await camera.drag([const Offset(206, 760), const Offset(206, 300)], seconds: 0.7);
    await camera.settle();
    await camera.roll(1);
  });

  take('training', (tester, camera) async {
    tester.keep(filmGames.take(5));
    await trainForWeeks(tester);
    await tester.openAt('/training');
    await camera.roll(1);
    camera.mark('mistakes');
    await camera.tap(find.text('Your mistakes'));
    await camera.settle();
    await camera.roll(1.2);
    camera.mark('solve');
    await camera.move(NormalMove.fromUci('e2c4'), pause: 0.25);
    await camera.settle();
    await camera.roll(1);
  });

  take('own', (tester, camera) async {
    tester.keep(filmGames.take(6));
    final finder = tester.app.read(puzzleFinderProvider.notifier)..start();
    camera.engineer.speed = 1000;
    while (tester.app.read(puzzleFinderProvider).isRunning) {
      await camera.wait(0.1);
    }
    finder.stop();
    camera.engineer.speed = 1;
    await tester.openAt('/training/own');
    await camera.roll(0.5);
    await camera.tap(find.text(hero));
    await camera.settle();
    camera.mark('list');
    await camera.roll(1);
    camera.mark('open');
    await camera.tap(find.byType(MiniBoard).first);
    await camera.settle();
    await camera.roll(0.5);
    await solve(tester, camera);
    await camera.roll(1.5);
  });

  take('puzzle', only: 'uOZqs', (tester, camera) async {
    await trainForWeeks(tester);
    await tester.openAt('/training/puzzles');
    await camera.wait(1.5);
    await camera.roll(0.5);
    camera.mark('solve');
    await solve(tester, camera);
    await camera.settle();
    camera.mark('done');
    await camera.roll(1.5);
  });

  take('streak', (tester, camera) async {
    await tester.openAt('/training/streak');
    await camera.wait(1);
    Future<void> solve({required bool films}) async {
      final go = films ? camera.roll : camera.wait;
      final before = tester.app.read(streakProvider).run!.score;
      while (tester.app.read(streakProvider).run!.score == before) {
        final run = tester.app.read(streakProvider).run!;
        expect(run.end, isNull);
        final move = run.exercise.solution.move;
        if (run.exercise.isUsersTurn) {
          if (films) {
            await camera.move(move);
          } else {
            tester.app.read(streakProvider.notifier).attempt(move);
          }
        }
        await go(0.2);
      }
      await go(0.7);
    }

    for (var solved = 0; solved < 11; solved++) {
      await solve(films: false);
    }
    await camera.wait(1);
    for (var solved = 0; solved < 3; solved++) {
      camera.mark('solve${solved + 1}');
      await solve(films: true);
    }
    await camera.roll(1);
  });

  take('storm', seed: 3, (tester, camera) async {
    await tester.openAt('/training/storm');
    await camera.wait(1.5);
    await camera.roll(0.3);
    for (var moves = 0; moves < 16; moves++) {
      final run = tester.app.read(stormProvider).run!;
      if (!run.exercise.isUsersTurn) {
        await camera.roll(0.05);
        moves--;
        continue;
      }
      camera.mark('move${moves + 1}');
      await camera.move(run.exercise.solution.move, pause: 0.05);
      await camera.roll(0.3);
    }
    await camera.roll(1);
  });

  take('openings', screen: Screens.tabletSideways, (tester, camera) async {
    await tester.openAt('/training/openings');
    await camera.wait(0.5);
    await camera.roll(0.6);
    for (final move in ['e4', 'e5', 'Nf3', 'Nc6', 'Bc4', 'Bc5', 'c3']) {
      camera.mark(move);
      final row = find.descendant(
        of: find.byType(BookMoves),
        matching: find.textContaining(figurine(move), findRichText: true),
      );
      await camera.tap(row.first);
      await camera.roll(0.45);
    }
    await camera.roll(1.5);
  });

  take('lines', (tester, camera) async {
    await trainForWeeks(tester);
    await tester.openAt('/training/openings/repeat');
    await camera.wait(1);
    await camera.roll(0.3);
    await solve(tester, camera, think: 0.25);
    await camera.settle();
    await camera.roll(1);
  });

  take('trap', (tester, camera) async {
    await trainForWeeks(tester);
    await tester.openAt('/training/traps/legal');
    await camera.wait(1);
    await camera.roll(0.3);
    await solve(tester, camera, think: 0.3);
    await camera.settle();
    camera.mark('mate');
    await camera.roll(1.5);
  });

  take('maia', preferences: asWhite, (tester, camera) async {
    await tester.openAt('/play');
    await camera.roll(0.6);
    camera.mark('rating');
    final slider = tester.getRect(find.byType(Slider));
    Offset at(int rating) =>
        Offset(slider.left + 24 + (slider.width - 48) * (rating - 600) / 2000, slider.center.dy);
    await camera.drag([at(1100), at(1900), at(1300)], seconds: 1.6);
    await camera.settle();
    await camera.roll(0.4);
    camera.mark('play');
    await camera.tap(find.widgetWithText(FilledButton, 'Play'));
    await camera.settle();
    // Maia 1300 has really played this. It takes back on d5, and forgets its bishop.
    await playAgainst(
      tester,
      camera,
      'e2e3 d7d5 g1f3 c8g4 c2c4 g8f6 b1c3 e7e6 d1a4 c7c6 c4d5 f6d5 a4g4 d5f6',
    );
    await camera.roll(2);
  });

  take('bots', preferences: asWhite, (tester, camera) async {
    await tester.openAt('/play');
    await camera.roll(0.4);
    camera.mark('bots');
    await camera.tap(find.text('Bots'));
    await camera.settle();
    await camera.roll(0.3);
    for (final bot in ['Comet', 'Magnet', 'Spark', 'Granite', 'Clamp', 'Frost', 'Mirage', 'Echo']) {
      camera.mark(bot);
      await camera.tap(find.text(bot));
      await camera.roll(0.35);
    }
    await camera.roll(0.8);
    camera.mark('Turochamp');
    await camera.tap(find.text('Turochamp'));
    await camera.settle();
    await camera.roll(2);
    camera.mark('Stockfish');
    await camera.tap(find.text('Stockfish'));
    await camera.settle();
    await camera.roll(0.4);
    camera.mark('level');
    final slider = tester.getRect(find.byType(Slider));
    await camera.drag([
      Offset(slider.left + 10, slider.center.dy),
      Offset(slider.right - 10, slider.center.dy),
    ], seconds: 1.2);
    await camera.roll(1);
  });

  // The real Mirage and the real Echo have played these games with tool/bot_match.dart.
  take('mirage', preferences: asWhite, (tester, camera) async {
    await startAgainst(tester, const CharacterOpponent(Character.mirage, 1400));
    await playAgainst(
      tester,
      camera,
      'e2e4 e7e5 d2d3 g8f6 b1c3 f8c5 g1f3 f6g4 d3d4 e5d4',
      films: false,
    );
    camera.mark('start');
    await playAgainst(
      tester,
      camera,
      'f3d4 g4f2 e1f2 d8f6 f2e3 b8c6 c3d5 c5d4 e3d3 c6e5 d3e2 f6f2',
    );
    camera.mark('mate');
    await camera.roll(2);
  });

  take('echo', preferences: asWhite, (tester, camera) async {
    await startAgainst(tester, const CharacterOpponent(Character.echo, 1400));
    await camera.roll(0.3);
    await playAgainst(
      tester,
      camera,
      'c2c4 c7c5 b1c3 b8c6 e2e4 e7e5 g2g3 g7g6 f1g2 f8g7 g1e2 g8e7 e1h1 e8h8 d2d3 d7d6',
    );
    await camera.roll(1);
  });

  take('turochamp', preferences: asWhite, (tester, camera) async {
    await startAgainst(tester, const ClassicOpponent(Classic.turochamp, 2));
    await camera.roll(0.3);
    await playAgainst(tester, camera, 'd2d4 e7e6 g1f3 b8c6 e2e3 h7h5 f1b5 a7a6 b5c6 d7c6');
    await camera.roll(1);
  });

  // The text is larger than at first, because it has to be readable in the film.
  take('book', screen: Screens.tablet, preferences: {PreferenceKey.bookTextSize: 'large'}, (
    tester,
    camera,
  ) async {
    final book = File(Platform.environment['BOOK']!).readAsBytesSync();
    web.pictures['${FreeBook.chessFundamentals.address}'] = book;
    await tester.openAt('/books');
    await camera.roll(0.5);
    camera.mark('get');
    await camera.tap(find.text('Get').first);
    await camera.settle();
    await camera.roll(0.4);
    camera.mark('open');
    await camera.tap(find.text('Chess Fundamentals').first);
    await camera.settle();
    camera.mark('contents');
    await camera.roll(0.5);
    await camera.drag([const Offset(410, 900), const Offset(410, 200)], seconds: 0.6);
    await camera.settle();
    final id = tester.app.read(bookShelfProvider).single.id;
    await tester.openAt('/books/$id/85');
    camera.mark('read');
    await camera.roll(1);
    for (var moves = 0; moves < 16; moves++) {
      camera.mark('turn${moves + 1}');
      await camera.tap(find.byTooltip('Next move'));
      await camera.roll(0.42);
    }
    await camera.roll(1);
  });

  take('idea', screen: window, (tester, camera) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[12]));
    await camera.roll(0.6);
    camera.mark('idea');
    await camera.dragPiece(NormalMove.fromUci('b8c6'), seconds: 0.6);
    await camera.settle();
    await camera.roll(0.3);
    await camera.dragPiece(NormalMove.fromUci('c4f7'), seconds: 0.6);
    await camera.settle();
    await camera.roll(0.8);
  });

  take('draw', screen: window, (tester, camera) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[13]));
    await tester.chooseFromMenu('Draw on the board');
    await camera.wait(0.5);
    await camera.roll(0.3);
    camera.mark('draw');
    Offset at(String square) => tester.centerOf(Square.fromName(square));
    await camera.drag([at('b3'), at('f7')], seconds: 0.6);
    await camera.roll(0.15);
    await camera.drag([at('c4'), at('f7')], seconds: 0.5);
    await camera.roll(0.15);
    await camera.tap(find.byTooltip('Red'));
    await camera.roll(0.1);
    await camera.tap(at('f7'));
    await camera.roll(1);
  });

  take('editor', screen: window, (tester, camera) async {
    await tester.openAt('/board/editor');
    await tester.tapAndSettle(find.text('Empty board'));
    await camera.wait(0.5);
    await camera.roll(0.3);
    final board = tester.getRect(find.byType(ChessboardEditor));
    Offset at(String name) {
      final square = Square.fromName(name);
      return board.topLeft + Offset(square.file + 0.5, 7.5 - square.rank) * (board.width / 8);
    }

    for (final (piece, squares) in [
      ('White king', 'g1'),
      ('Black king', 'g8'),
      ('Black pawn', 'f7 g7 h7'),
      ('White pawn', 'f2 g2 h2'),
      ('White rook', 'd1 e1'),
      ('Black rook', 'a8 f8'),
      ('White queen', 'b3'),
      ('Black queen', 'c7'),
    ]) {
      await camera.tap(find.byTooltip(piece));
      for (final square in squares.split(' ')) {
        camera.mark(square);
        await camera.tap(at(square));
        await camera.roll(0.08);
      }
    }
    await camera.roll(1);
  });

  take('engine', screen: window, preferences: {PreferenceKey.engineDepth: 'unlimited'}, (
    tester,
    camera,
  ) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[14]));
    await camera.roll(0.5);
    camera.mark('engine');
    await camera.tap(find.text('Engine'));
    await camera.roll(6);
  });

  // What the hero plays as White, from the games that are in the app.
  take('played', screen: Screens.tabletSideways, (tester, camera) async {
    tester.keep(filmGames);
    await tester.openAt('/games/players/lichess/$hero/plays');
    await camera.wait(1);
    await camera.roll(0.6);
    for (final move in ['e4', 'e5', 'Nf3', 'Nc6']) {
      camera.mark(move);
      final row = find.descendant(
        of: find.byType(BookMoves).first,
        matching: find.textContaining(figurine(move), findRichText: true),
      );
      await camera.tap(row.first);
      await camera.roll(0.45);
    }
    await camera.roll(1.5);
  });

  // A knight that looks for f7, and is not covered any more.
  take('coach', preferences: withCoach, (tester, camera) async {
    await prepareBlunder(tester, camera);
    await camera.roll(0.5);
    camera.mark('blunder');
    await camera.move(NormalMove.fromUci(blunder), pause: 0.25);
    for (var tries = 0; tries < 600 && !tester.app.read(playProvider)!.isPaused; tries++) {
      await camera.roll(1 / Camera.rate);
    }
    expect(tester.app.read(playProvider)!.isPaused, isTrue);
    camera.mark('pause');
    await camera.roll(2.5);
    camera.mark('back');
    maia.moves.add('g8f6');
    await camera.tap(find.byTooltip('Take back'));
    await camera.settle();
    await camera.roll(0.4);
    camera.mark('better');
    await camera.move(NormalMove.fromUci('c2c3'), pause: 0.25);
    await camera.roll(2.5);
  });

  take(
    'people',
    preferences: {
      ...asWhite,
      PreferenceKey.playPairing: 'people',
      PreferenceKey.playWhiteName: 'Ada',
      PreferenceKey.playBlackName: 'Charles',
      PreferenceKey.playTurning: 'board',
    },
    (tester, camera) async {
      await tester.openAt('/play');
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
      await camera.wait(0.5);
      await camera.roll(0.4);
      for (final (index, move) in ['e2e4', 'c7c5', 'g1f3', 'd7d6', 'd2d4', 'c5d4'].indexed) {
        camera.mark('move${index + 1}');
        await camera.move(NormalMove.fromUci(move), pause: 0.15);
        await camera.settle();
        await camera.roll(0.3);
      }
      await camera.roll(1);
    },
  );

  take('match', preferences: twoBots, (tester, camera) async {
    await startMatch(tester);
    await waitForMoves(tester, camera, 13);
    camera.mark('start');
    await waitForMoves(tester, camera, 21, films: true);
    camera.mark('mate');
    await camera.roll(2);
  });

  take('marks', screen: window, (tester, camera) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[22]));
    await camera.roll(0.5);
    camera.mark('signs');
    for (final kind in shownMarks) {
      await tester.app.read(markSettingsProvider.notifier).turnOnAt(MarkPlace.analysing, kind);
      await camera.roll(0.4);
    }
    camera.mark('next');
    for (var moves = 0; moves < 3; moves++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await camera.roll(0.8);
    }
    await camera.roll(1);
  });

  // One picture of what the app starts with, and then one of each board, every time with other pieces.
  take('designs', (tester, camera) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[27]));
    await camera.wait(0.4);
    await camera.roll(1 / Camera.rate);
    for (final (index, board) in BoardDesign.values.indexed) {
      final pieces = PieceDesign.values[index * 5 % PieceDesign.values.length];
      await showDesign(tester, board, pieces);
      await camera.wait(0.4);
      camera.mark('${board.name} ${pieces.name}');
      await camera.roll(1 / Camera.rate);
    }
  });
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
