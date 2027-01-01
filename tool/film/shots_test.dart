// Takes the screenshots that go with the films about the sections: build/film/pictures/shots. README.md says how.
// stage/films/cards.js puts a headline beside each of them.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/reader_controller.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/storage/preferences.dart';

import '../../test/flutter_test_config.dart';
import '../../test/support/app.dart';
import 'camera.dart';
import 'crew.dart';
import 'scenes.dart';
import 'sets.dart';

/// After the move that lost the first game of the film.
const _blunder = 35;

void main() {
  setUpAll(() => testExecutable(() {}));

  // Today.
  _shot('today-1-page', (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training');
  });
  _shot('today-2-exercise', (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training/today');
    await camera.wait(1);
    await tester.tapMoves(['e2e4']);
    await camera.wait(2);
  });
  _shot('today-3-own-games', (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training/games');
  });
  _shot('today-4-puzzle', only: 'uOZqs', (tester, camera) async {
    await trainForWeeks(tester);
    await tester.openAt('/training/puzzles');
    await _readFiles(tester, camera);
    await solve(tester, camera, films: false);
  });
  _shot('today-5-progress', (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training/progress');
  });
  _shot('today-6-computer', screen: window, (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training');
  });

  // Play.
  _shot('play-1-maia', preferences: asWhite, (tester, camera) => tester.openAt('/play'));
  _shot('play-2-bots', preferences: asWhite, (tester, camera) async {
    await tester.openAt('/play');
    await tester.tapAndSettle(find.text('Bots'));
    await tester.tapAndSettle(find.text('Mirage'));
  });
  _shot('play-3-coach', preferences: withCoach, (tester, camera) async {
    await prepareBlunder(tester, camera);
    await tester.tapMoves([blunder]);
    await camera.wait(3);
    expect(tester.app.read(playProvider)!.isPaused, isTrue);
  });
  _shot('play-4-help', preferences: asWhite, (tester, camera) async {
    await tester.app.read(explainMovesProvider.notifier).select(true);
    await tester.openAt('/play/options');
  });
  _shot('play-5-two-bots', preferences: twoBots, (tester, camera) async {
    await startMatch(tester);
    await waitForMoves(tester, camera, 21);
  });
  _shot('play-6-computer', screen: window, preferences: asWhite, (tester, camera) async {
    await startAgainst(tester, const CharacterOpponent(Character.mirage, 1400));
    // The real Mirage has played this with tool/bot_match.dart.
    await playAgainst(
      tester,
      camera,
      'e2e4 e7e5 d2d3 g8f6 b1c3 f8c5 g1f3 f6g4 d3d4 e5d4 f3d4 g4f2 e1f2 d8f6 f2e3 b8c6',
      films: false,
    );
  });

  // Games.
  _shot('games-1-player', (tester, camera) async {
    connect();
    tester.keep(filmGames);
    await tester.openAt('/games/players/lichess/$hero');
  });
  _shot('games-2-report', (tester, camera) => _openReport(tester));
  _shot('games-3-insights', (tester, camera) async {
    tester.keep(filmGames);
    await tester.openAt('/games/insights');
  });
  _shot('games-4-practice', (tester, camera) async {
    final [id, ...] = tester.keep(filmGames);
    await tester.openAt('/games/$id');
    tester.app.read(reportProvider(id).notifier).startPractice();
    await tester.pumpAndSettle();
    await tester.tapMoves(['e2c4']);
  });
  _shot('games-5-ratings', (tester, camera) async {
    connect();
    tester.keep(filmGames);
    await tester.openAt('/games/players/lichess/$hero/ratings');
  });
  _shot('games-6-computer', screen: window, (tester, camera) => _openReport(tester));

  // Books, and sets of puzzles.
  _shot('books-1-reader', screen: window, (tester, camera) => _openBook(tester));
  _shot('books-2-phone', (tester, camera) => _openBook(tester));
  _shot('books-3-new-set', (tester, camera) async {
    await trainForWeeks(tester);
    await tester.openAt('/training/sets/new?method=woodpecker');
    await _readFiles(tester, camera);
    await tester.tapAndSettle(find.text('How many'));
    await _readFiles(tester, camera);
  });
  _shot('books-4-woodpecker', (tester, camera) async {
    final id = await keepWoodpecker(tester, left: 0);
    await tester.openAt('/training/woodpecker/$id');
  });
  _shot('books-5-spaced', (tester, camera) async {
    final id = await keepSpaced(tester);
    await tester.openAt('/training/spaced/$id');
  });
  _shot('books-6-comes-back', (tester, camera) async {
    final id = await keepSpaced(tester);
    await tester.openAt('/training/spaced/$id/train');
    await camera.wait(1);
    await solve(tester, camera, films: false);
  });

  // Threats and key elements.
  _shot('threats-1-computer', screen: window, (tester, camera) async {
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[24]));
    for (final kind in shownMarks) {
      await tester.app.read(markSettingsProvider.notifier).turnOnAt(MarkPlace.analysing, kind);
    }
  });
  for (final (index, (path, kind)) in [
    ('threats', MarkKind.undefended),
    ('threats', MarkKind.mateThreat),
    ('threats', MarkKind.discoveredAttack),
    ('key-elements', MarkKind.pin),
    ('key-elements', MarkKind.passedPawn),
    ('key-elements', MarkKind.trapped),
  ].indexed) {
    _shot('threats-${index + 2}-${kind.name}', (tester, camera) async {
      await tester.openAt('/play/options/marks/$path');
      final kinds = path == 'threats' ? MarkKind.threats : MarkKind.keyElements;
      for (var skipped = kinds.indexOf(kind); skipped > 0; skipped--) {
        await tester.tapAndSettle(find.byType(FilledButton));
      }
    });
  }
  _shot('threats-8-while-you-play', preferences: asWhite, (tester, camera) async {
    await _showMarksInPlay(tester);
    await startAgainst(tester, const MaiaOpponent(1500));
    await playAgainst(tester, camera, 'e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 d8h4', films: false);
  });
  _shot('threats-9-choose', (tester, camera) async {
    await _showMarksInPlay(tester);
    await tester.openAt('/play/options/marks');
  });
}

/// Waits for the puzzles, which the app reads from files. Time that is only played does not help there.
Future<void> _readFiles(WidgetTester tester, Camera camera) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await camera.wait(0.3);
  }
}

Future<void> _showMarksInPlay(WidgetTester tester) async {
  final settings = tester.app.read(markSettingsProvider.notifier);
  for (final kind in [MarkKind.pin, MarkKind.undefended, MarkKind.kingInReach]) {
    await settings.turnOnAt(MarkPlace.playing, kind);
  }
}

Future<void> _openReport(WidgetTester tester) async {
  final [lost, ...] = tester.keep(filmGames);
  await tester.openAt('/games/$lost');
  tester.app.read(reportProvider(lost).notifier).goToMove(_blunder);
}

/// Opens the annotated game of Capablanca that the film shows.
Future<void> _openBook(WidgetTester tester) async {
  final id = await tester.app.read(bookShelfProvider.notifier).add((
    name: 'Chess Fundamentals.pgn',
    bytes: File(Platform.environment['BOOK']!).readAsBytesSync(),
  ));
  await tester.openAt('/books/$id/85');
  final place = (book: id!, number: 85);
  tester.app
      .read(readerProvider(place).notifier)
      .goTo(tester.app.read(readerProvider(place))!.game.toEnd().moves[13]);
}

/// Shows something, and takes a picture of it that is sharp on every screen.
void _shot(
  String name,
  Future<void> Function(WidgetTester tester, Camera camera) show, {
  Size screen = Screens.phone,
  Map<PreferenceKey, Object> preferences = const {},
  String? only,
}) => act(
  name,
  (tester, camera) async {
    await show(tester, camera);
    final density = screen == Screens.phone ? 3.0 : 2.0;
    tester.view
      ..devicePixelRatio = density
      ..physicalSize = screen * density;
    await tester.pumpAndSettle();
    await camera.wait(0.6);
    await camera.photograph('shots/$name');
  },
  screen: screen,
  preferences: preferences,
  only: only,
);
