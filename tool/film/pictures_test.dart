// Takes the pictures of the website, with the player of the film: build/film/pictures. README.md says how.
import 'dart:io';

import 'package:dartchess/dartchess.dart' show CommentShapeColor, NormalMove, Square;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_design.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/reader_controller.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/openings/played_tab.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/settings/board_gallery.dart';
import 'package:rooklab/features/training/storm_controller.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/training/openings.dart';

import '../../test/flutter_test_config.dart';
import '../../test/support/app.dart';
import '../../test/support/games.dart' hide operaGame;
import 'camera.dart';
import 'crew.dart';
import 'scenes.dart';

/// After the move that lost the first game of the film.
const _blunder = 35;

/// Maia 1300 has really played this. It takes back on d5, and forgets its bishop.
const _maiaGame = 'e2e3 d7d5 g1f3 c8g4 c2c4 g8f6 b1c3 e7e6 d1a4 c7c6 c4d5 f6d5 a4g4 d5f6';

void main() {
  setUpAll(() => testExecutable(() {}));

  // The phone.
  _picture('phone-report', (tester, camera) => _openReport(tester));

  _picture('phone-why', (tester, camera) async {
    await _openReport(tester);
    await tester.chooseTab('Why?');
  });

  _picture('phone-practice', (tester, camera) async {
    final [id, ...] = tester.keep(filmGames);
    await tester.openAt('/games/$id');
    tester.app.read(reportProvider(id).notifier).startPractice();
    await tester.pumpAndSettle();
    await tester.tapMoves(['e2c4']);
    await camera.wait(1);
  });

  _picture('phone-insights', (tester, camera) => _openInsights(tester));

  _picture('phone-progress', (tester, camera) => _openInsights(tester, part: 'Over time'));

  _picture('phone-training', (tester, camera) async {
    tester.keep(filmGames.take(5));
    await trainForWeeks(tester);
    await tester.openAt('/training');
  });

  _picture('phone-puzzle', only: 'uOZqs', (tester, camera) => _solvePuzzle(tester, camera));

  _picture('phone-storm', seed: 3, (tester, camera) async {
    await tester.openAt('/training/storm');
    await camera.wait(1);
    for (var moves = 0; moves < 40; moves++) {
      final exercise = tester.app.read(stormProvider).run!.exercise;
      if (exercise.isUsersTurn) {
        await tester.app.read(stormProvider.notifier).attempt(exercise.solution.move);
      }
      await camera.wait(1.6);
    }
  });

  _picture('phone-openings', (tester, camera) => _openExplorer(tester, camera));

  _picture('phone-maia', preferences: asWhite, (tester, camera) async {
    await startAgainst(tester, const MaiaOpponent(1300));
    await playAgainst(tester, camera, _maiaGame, films: false);
    await camera.wait(1);
  });

  _picture('phone-coach', preferences: withCoach, (tester, camera) async {
    await prepareBlunder(tester, camera);
    await tester.tapMoves([blunder]);
    await camera.wait(3);
    expect(tester.app.read(playProvider)!.isPaused, isTrue);
  });

  _picture('phone-match', preferences: twoBots, (tester, camera) async {
    await startMatch(tester);
    await waitForMoves(tester, camera, 21);
    await camera.wait(1);
  });

  _picture('phone-played', (tester, camera) async {
    tester.keep(filmGames);
    await tester.openAt('/games/players/lichess/$hero/plays');
    final board = tester.app.read(
      playedBoardProvider(const GamesOfPlayer(GameSite.lichess, hero)).notifier,
    );
    for (final move in ['e2e4', 'e7e5', 'g1f3', 'b8c6']) {
      board.play(NormalMove.fromUci(move));
    }
    await camera.wait(1);
  });

  _picture('phone-bots', preferences: asWhite, (tester, camera) async {
    await tester.openAt('/play');
    await tester.tapAndSettle(find.text('Bots'));
    await tester.tapAndSettle(find.text('Mirage'));
  });

  _picture('phone-book', (tester, camera) => _openBook(tester, camera));

  _picture('phone-boards', (tester, camera) => _openGallery(tester));

  // The tablet.
  _picture(
    'tablet-report',
    screen: Screens.tabletSideways,
    (tester, camera) => _openReport(tester),
  );

  _picture(
    'tablet-openings',
    screen: Screens.tabletSideways,
    (tester, camera) => _openExplorer(tester, camera),
  );

  _picture(
    'tablet-book',
    screen: Screens.tabletSideways,
    (tester, camera) => _openBook(tester, camera),
  );

  _picture(
    'tablet-mistakes',
    screen: Screens.tabletSideways,
    (tester, camera) => _openInsights(tester, part: 'Why your moves were mistakes'),
  );

  _picture('tablet-mirage', screen: Screens.tabletSideways, preferences: asWhite, (
    tester,
    camera,
  ) async {
    await startAgainst(tester, const CharacterOpponent(Character.mirage, 1400));
    // The real Mirage has played this with tool/bot_match.dart.
    await playAgainst(
      tester,
      camera,
      'e2e4 e7e5 d2d3 g8f6 b1c3 f8c5 g1f3 f6g4 d3d4 e5d4 f3d4 g4f2 e1f2 d8f6 f2e3 b8c6',
      films: false,
    );
    await camera.wait(1);
  });

  _picture(
    'tablet-boards',
    screen: Screens.tabletSideways,
    (tester, camera) => _openGallery(tester),
  );

  // The computer.
  _picture(
    'desktop-engine',
    screen: window,
    preferences: {PreferenceKey.engineDepth: 'unlimited'},
    (tester, camera) async {
      await tester.openAt(boardLocation);
      final game = readGame(operaGame).game.toEnd();
      await tester.show(game.goTo(game.moves[14]));
      await tester.tap(find.text('Engine'));
      await camera.wait(7);
    },
  );

  _picture('desktop-report', screen: window, (tester, camera) => _openReport(tester));

  _picture('desktop-games', screen: window, (tester, camera) async {
    tester.keep(filmGames);
    await tester.openAt('/games/players/lichess/$hero');
  });

  _picture(
    'desktop-progress',
    screen: window,
    (tester, camera) => _openInsights(tester, part: 'Over time'),
  );

  // The only one in colours that somebody has chosen. Its caption says so.
  _picture(
    'desktop-puzzle',
    screen: window,
    only: 'uOZqs',
    preferences: {
      PreferenceKey.themeMode: 'light',
      PreferenceKey.appColors: 'paper',
      PreferenceKey.boardColors: 'sand',
    },
    (tester, camera) => _solvePuzzle(tester, camera),
  );

  _picture('desktop-drawing', screen: window, (tester, camera) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[12]));
    tester.app.read(boardControllerProvider.notifier)
      ..draw(Square.b3, Square.f7)
      ..draw(Square.c4, Square.f7)
      ..take(CommentShapeColor.red)
      ..draw(Square.f7, Square.f7)
      ..annotate(note: 'Both pieces look at f7.', glyphs: [5]);
    await tester.pumpAndSettle();
  });

  _picture('desktop-marks', screen: window, (tester, camera) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[24]));
    for (final kind in shownMarks) {
      await tester.app.read(markSettingsProvider.notifier).turnOnAt(MarkPlace.analysing, kind);
    }
    await tester.pumpAndSettle();
  });

  _picture('desktop-book', screen: window, (tester, camera) => _openBook(tester, camera));

  _picture('desktop-maia', screen: window, preferences: asWhite, (tester, camera) async {
    await startAgainst(tester, const MaiaOpponent(1300));
    await playAgainst(tester, camera, _maiaGame, films: false);
    await camera.wait(1);
  });

  // Some boards, for the wall on the first page.
  act('boards', (tester, camera) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[27]));
    for (final (index, (board, pieces)) in _boards.indexed) {
      await showDesign(
        tester,
        BoardDesign.values.firstWhere((it) => it.name == board),
        PieceDesign.values.firstWhere((it) => it.name == pieces),
      );
      await camera.wait(0.4);
      await camera.photograph('board-$index');
    }
  });
}

/// Boards with the pieces that are shown on them, the first as the app has them from the start.
const _boards = [
  ('wood9', 'cburnett'),
  ('petrol', 'staunty'),
  ('casal', 'pixel_neon'),
  ('clouds_rose', 'caliente_wood'),
  ('blue', 'anarchy'),
  ('leather3', 'echiquier'),
  ('rainbow_night', 'pirouetti_summer'),
  ('danny_green', 'icpieces'),
  ('qootee', 'horsey_pink'),
];

Future<void> _openReport(WidgetTester tester) async {
  tester.keep(filmGames);
  await tester.openAt('/games/${tester.firstGame}');
  tester.app.read(reportProvider(tester.firstGame).notifier).goToMove(_blunder);
  await tester.pumpAndSettle();
}

Future<void> _openInsights(WidgetTester tester, {String? part}) async {
  tester.keep(filmGames);
  await tester.openAt('/games/insights');
  if (part == null) return;
  await tester.ensureVisible(find.text(part));
  await tester.pumpAndSettle();
}

Future<void> _openExplorer(WidgetTester tester, Camera camera) async {
  await tester.openAt('/training/openings');
  tester.app.read(explorerProvider.notifier).open(Opening.gameOf('e4 e5 Nf3 Nc6 Bc4'));
  await camera.wait(1);
}

Future<void> _solvePuzzle(WidgetTester tester, Camera camera) async {
  await trainForWeeks(tester);
  await tester.openAt('/training/puzzles');
  while (find.byType(ExerciseView).evaluate().isEmpty) {
    // The puzzles are read in real time.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await camera.wait(0.1);
  }
  await camera.wait(1.5);
  await solve(tester, camera, films: false);
  await camera.wait(1);
}

/// Opens the annotated game of Capablanca that the film shows.
Future<void> _openBook(WidgetTester tester, Camera camera) async {
  final book = File(Platform.environment['BOOK']!).readAsBytesSync();
  final id = await tester.app.read(bookShelfProvider.notifier).add((
    name: 'Chess Fundamentals.pgn',
    bytes: book,
  ));
  await tester.openAt('/books/$id/85');
  final place = (book: id!, number: 85);
  tester.app
      .read(readerProvider(place).notifier)
      .goTo(tester.app.read(readerProvider(place))!.game.toEnd().moves[13]);
  await camera.wait(1);
}

Future<void> _openGallery(WidgetTester tester) async {
  await tester.openAt(BoardGallery.path);
  // Decoding takes real time, and a page asks for more pictures once it is there.
  for (var tries = 0; tries < 6; tries++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
  }
}

/// Shows something, and takes a picture of it.
void _picture(
  String name,
  Future<void> Function(WidgetTester tester, Camera camera) show, {
  Size screen = Screens.phone,
  Map<PreferenceKey, Object> preferences = const {},
  int seed = 1,
  String? only,
}) => act(
  name,
  (tester, camera) async {
    await show(tester, camera);
    await camera.photograph();
  },
  screen: screen,
  preferences: preferences,
  seed: seed,
  only: only,
);
