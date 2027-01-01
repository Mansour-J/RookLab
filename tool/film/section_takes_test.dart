// Films the app for the films about its sections. takes_test.dart has the scenes of the film on the website, and those
// films use them too. README.md says how.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/reader_controller.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/storage/preferences.dart';

import '../../test/flutter_test_config.dart';
import '../../test/support/app.dart';
import 'crew.dart';
import 'scenes.dart';
import 'sets.dart';

void main() {
  setUpAll(() => testExecutable(() {}));

  // The first page, with everything that somebody who trains has on it.
  take('today', (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training');
    await camera.wait(0.5);
    await camera.roll(1.6);
    camera.mark('start');
    await camera.tap(find.widgetWithText(FilledButton, 'Start'));
    await camera.settle();
    await camera.roll(0.4);
    for (var exercises = 0; exercises < 4; exercises++) {
      camera.mark('exercise${exercises + 1}');
      await solve(tester, camera, think: 0.25);
      await camera.settle(most: 1);
      await camera.roll(0.5);
      await goOn(tester, camera);
    }
    await camera.roll(0.5);
  });

  take('mine', (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training/games');
    await camera.wait(0.5);
    await camera.roll(1.5);
    camera.mark('scroll');
    await camera.drag([const Offset(206, 760), const Offset(206, 330)], seconds: 0.8);
    await camera.settle();
    await camera.roll(1.5);
  });

  take('progress', (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training/progress');
    await camera.wait(0.5);
    await camera.roll(1.2);
    for (var pages = 0; pages < 2; pages++) {
      camera.mark('scroll${pages + 1}');
      await camera.drag([const Offset(206, 780), const Offset(206, 260)], seconds: 0.8);
      await camera.settle();
      await camera.roll(1.2);
    }
  });

  // Somebody sets up a game: who they play, which side, and with what clock.
  take('setup', preferences: asWhite, (tester, camera) async {
    await tester.openAt('/play');
    await tester.tapAndSettle(find.text('Stockfish'));
    await camera.wait(0.3);
    await camera.roll(0.5);
    await camera.drag([const Offset(206, 740), const Offset(206, 250)], seconds: 0.7);
    await camera.settle();
    await camera.roll(0.3);
    for (final choice in ['Black', '15+10', '3+2', 'Chess960']) {
      final label = find.text(choice).hitTestable();
      if (label.evaluate().isEmpty) continue;
      camera.mark(choice);
      await camera.tap(label.first);
      await camera.settle(most: 0.5);
      await camera.roll(0.45);
    }
    camera.mark('clock');
    await camera.tap(find.text('Other clock').hitTestable());
    await camera.settle();
    await camera.roll(2);
  });

  // How much help there is, switch by switch.
  take('help', preferences: asWhite, (tester, camera) async {
    await tester.openAt('/play/options');
    await camera.wait(0.3);
    await camera.roll(0.8);
    for (final (index, label) in [
      'Explain every move',
      'Judge the computer’s moves',
      'Evaluation bar',
    ].indexed) {
      camera.mark('switch${index + 1}');
      await camera.tap(find.text(label));
      await camera.settle(most: 0.6);
      await camera.roll(0.5);
    }
    await camera.roll(1);
  });

  // A game with all of that help.
  take('helped', preferences: withCoach, (tester, camera) async {
    await tester.app.read(explainMovesProvider.notifier).select(true);
    await tester.app.read(playEvaluationBarProvider.notifier).select(true);
    camera.engineer.speed = 8;
    await startAgainst(tester, const MaiaOpponent(1300));
    await camera.wait(2);
    await playAgainst(tester, camera, 'e2e4 e7e5 g1f3 b8c6', films: false);
    await camera.wait(1);
    await camera.roll(0.4);
    await playAgainst(tester, camera, 'f1c4 f8c5 c2c3 g8f6');
    await camera.roll(2);
  });

  // The page of a player: the games, what they play, and how their rating moves.
  take('player', (tester, camera) async {
    connect();
    tester.keep(filmGames);
    await tester.openAt('/games/players/lichess/$hero');
    await camera.wait(0.3);
    await camera.roll(1);
    camera.mark('filter');
    await camera.tap(find.widgetWithText(OutlinedButton, 'Filter').hitTestable());
    await camera.settle();
    await camera.roll(1.6);
    await tester.tapAndSettle(find.text('Close'));
    await tester.openAt('/games/players/lichess/$hero/ratings');
    await camera.wait(0.3);
    camera.mark('ratings');
    await camera.roll(2);
  });

  // The next move of Capablanca is hidden, and somebody has to find it.
  take('guess', preferences: {PreferenceKey.bookTextSize: 'large'}, (tester, camera) async {
    final id = await tester.app.read(bookShelfProvider.notifier).add((
      name: 'Chess Fundamentals.pgn',
      bytes: File(Platform.environment['BOOK']!).readAsBytesSync(),
    ));
    await tester.openAt('/books/$id/85');
    final place = (book: id!, number: 85);
    final reader = tester.app.read(readerProvider(place).notifier);
    final moves = tester.app.read(readerProvider(place))!.game.toEnd().moves;
    reader.goTo(moves[13]);
    await camera.wait(0.6);
    await camera.roll(0.8);
    camera.mark('guess');
    reader.guess();
    await camera.settle();
    await camera.roll(0.8);
    for (var guesses = 0; guesses < 3; guesses++) {
      final state = tester.app.read(readerProvider(place))!;
      final played = state.game.moves.length;
      camera.mark('move${guesses + 1}');
      await camera.move(moves[played].move, pause: 0.3);
      // The other side answers by itself.
      await camera.settle(most: 1);
      await camera.roll(1.1);
    }
    await camera.roll(0.6);
  });

  // A new set of puzzles.
  take('newset', (tester, camera) async {
    await trainForWeeks(tester);
    await tester.openAt('/training/sets/new?method=woodpecker');
    await camera.wait(0.5);
    await camera.roll(0.8);
    camera.mark('about');
    await camera.tap(find.text('About'));
    await camera.settle();
    await camera.roll(0.3);
    for (final theme in ['Fork', 'Pin', 'Skewer']) {
      final chip = find.widgetWithText(FilterChip, theme);
      await tester.ensureVisible(chip);
      await camera.settle();
      camera.mark(theme);
      await camera.tap(chip);
      await camera.roll(0.35);
    }
    await camera.roll(0.4);
    await tester.ensureVisible(find.text('How hard'));
    camera.mark('hard');
    await camera.tap(find.text('How hard'));
    await camera.settle();
    await camera.roll(1);
    await tester.ensureVisible(find.text('How many'));
    camera.mark('many');
    await camera.tap(find.text('How many'));
    await camera.settle();
    await camera.roll(1.4);
  });

  // Some puzzles in the sixth cycle of Woodpecker. They are known by now, so it goes quickly.
  take('pecker', (tester, camera) async {
    final id = await keepWoodpecker(tester);
    await tester.openAt('/training/woodpecker/$id/train');
    await camera.wait(0.8);
    await camera.roll(0.4);
    for (var puzzles = 0; puzzles < 4; puzzles++) {
      camera.mark('puzzle${puzzles + 1}');
      await solve(tester, camera, think: 0.3);
      await camera.settle(most: 0.4);
      await camera.roll(0.5);
      await goOn(tester, camera);
    }
    await camera.roll(0.5);
  });

  // What six cycles have changed.
  take('cycles', (tester, camera) async {
    final id = await keepWoodpecker(tester, left: 0);
    await tester.openAt('/training/woodpecker/$id');
    await camera.wait(0.5);
    await camera.roll(1.5);
    camera.mark('scroll');
    await camera.drag([const Offset(206, 760), const Offset(206, 330)], seconds: 0.8);
    await camera.settle();
    await camera.roll(1.5);
  });

  take('rhythm', (tester, camera) async {
    final id = await keepSpaced(tester);
    await tester.openAt('/training/spaced/$id/train');
    await camera.wait(0.5);
    await camera.roll(0.4);
    for (var puzzles = 0; puzzles < 3; puzzles++) {
      camera.mark('puzzle${puzzles + 1}');
      await solve(tester, camera, think: 0.4);
      await camera.settle(most: 0.6);
      camera.mark('back${puzzles + 1}');
      await camera.roll(1);
      await goOn(tester, camera);
    }
    await camera.roll(0.5);
  });

  take('memory', (tester, camera) async {
    final id = await keepSpaced(tester);
    await tester.openAt('/training/spaced/$id');
    await camera.wait(0.5);
    await camera.roll(1.5);
    for (var pages = 0; pages < 2; pages++) {
      camera.mark('scroll${pages + 1}');
      await camera.drag([const Offset(206, 780), const Offset(206, 300)], seconds: 0.8);
      await camera.settle();
      await camera.roll(1.2);
    }
  });

  // What each sign means, with an example.
  for (final (name, path, kinds) in [
    ('redsigns', 'threats', MarkKind.threats),
    ('bluesigns', 'key-elements', MarkKind.keyElements),
  ]) {
    take(name, (tester, camera) async {
      await tester.openAt('/play/options/marks/$path');
      await camera.wait(0.5);
      for (final kind in kinds) {
        camera.mark(kind.name);
        await camera.roll(1.2);
        if (kind == kinds.last) break;
        await camera.tap(find.byType(FilledButton));
        await camera.settle(most: 0.6);
      }
      await camera.roll(0.8);
    });
  }

  // The signs in a game against Maia, which has pinned a knight.
  take('signsinplay', preferences: asWhite, (tester, camera) async {
    final settings = tester.app.read(markSettingsProvider.notifier);
    for (final kind in [MarkKind.pin, MarkKind.undefended, MarkKind.kingInReach]) {
      await settings.turnOnAt(MarkPlace.playing, kind);
    }
    await startAgainst(tester, const MaiaOpponent(1500));
    await playAgainst(tester, camera, 'e2e4 e7e5 g1f3 d7d6 d2d4 c8g4', films: false);
    await camera.wait(0.5);
    await camera.roll(0.8);
    camera.mark('moves');
    await playAgainst(tester, camera, 'd4e5 g4f3 d1f3 d6e5 f1c4 g8f6 f3b3 b7b6');
    await camera.roll(1.5);
  });

  // From "While you play" to the first two signs.
  take('choose', (tester, camera) async {
    await tester.openAt('/play/options');
    await camera.wait(0.3);
    await camera.roll(0.9);
    camera.mark('open');
    await camera.tap(find.text('Threats and key elements'));
    await camera.settle();
    await camera.roll(0.7);
    camera.mark('place');
    await camera.tap(find.text('While you play').last);
    await camera.roll(0.6);
    await camera.drag([const Offset(206, 760), const Offset(206, 380)], seconds: 0.7);
    await camera.settle();
    for (final label in ['Undefended piece', 'Mate threat']) {
      camera.mark(label);
      await camera.tap(find.text(label).hitTestable());
      await camera.roll(0.5);
    }
    await camera.roll(1.2);
  });
}
