// STATISTICS.md promises that only games against the computer are counted. These are the others.
import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';

import '../support/app.dart';

import '../support/downloads.dart';
import '../support/post_hog.dart';

const _comet = CharacterOpponent(Character.comet, 1100);
const _maia = MaiaOpponent(1500);

late FakePostHog _postHog;

extension on WidgetTester {
  PlayController get play => container().read(playProvider.notifier);
  bool get hasFailed => container().read(playProvider)!.hasFailed;

  /// Opens the page before a game, for somebody who has nothing against the statistics.
  Future<void> openCounted({FakeDownloads? downloads}) async {
    _postHog = FakePostHog();
    savedTexts['statistics.json'] = '{"version": 1, "id": "somebody", "since": 0, "waiting": []}';
    await startApp(onBoard: false, postHog: _postHog, downloads: downloads);
    // After an hour, nothing is counted by itself any more in this visit.
    await pump(const Duration(hours: 1));
    await takeTold();
    await openAt('/play');
  }

  /// Everything that was sent since the last time that somebody asked.
  Future<List<String>> takeTold() async {
    await pump(const Duration(seconds: 10));
    final told = _postHog.told;
    _postHog.clear();
    return told;
  }

  Future<void> startMatch({Opponent white = _comet, Opponent black = _maia}) async {
    play.start(
      GameSetup.between(white: white, black: black, timeControl: null),
      userName: 'You',
    );
    await pump();
    await pump();
  }

  Future<void> watchOneMove() async {
    await pump(MatchSpeed.normal.shortestMove);
    await pump();
    await pump();
  }
}

void main() {
  testWidgets('nothing is told about a game between two people', (tester) async {
    await tester.openCounted();
    await tester.tapAndSettle(find.text('Two players'));
    await tester.tapAndSettle(startGameButton);
    await tester.tapMoves(['e2e4', 'e7e5']);
    await tester.openScreen('Settings');
    await tester.openScreen('Play');
    // One that is left for another, and two that end.
    await tester.chooseFromMenu('New game');
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'New game'));
    await tester.tapAndSettle(startGameButton);
    await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
    expect(find.text('Black wins'), findsOneWidget);
    await tester.tapAndSettle(find.text('Rematch'));
    tester.play.agreeOnDraw();
    expect(await tester.takeTold(), isEmpty);

    // One against the computer is counted, so somebody has listened all the time.
    tester.play.start(
      const GameSetup(opponent: _maia, side: Side.white, timeControl: null, hasHelp: false),
      userName: 'You',
    );
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), [
      'app:area_use {area: play}',
      startsWith('play:game_start {opponent: maia'),
    ]);
  });

  testWidgets('nothing is told about a match of two bots', (tester) async {
    await tester.openCounted();
    maia.moves.addAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
    await tester.tapAndSettle(find.text('Two bots'));
    await tester.tap(startGameButton);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.watchOneMove();
    }
    await tester.pumpAndSettle();
    expect(find.text('Black wins'), findsOneWidget);
    await tester.tap(find.text('Rematch'));
    await tester.watchOneMove();
    await tester.watchOneMove();
    await tester.openScreen('Settings');
    await tester.openScreen('Play');
    tester.play.close();
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), isEmpty);
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('nor when a bot breaks, or never answers', (tester) async {
    await tester.openCounted();
    maia.isBroken = true;
    await tester.startMatch();
    await tester.watchOneMove();
    expect(tester.hasFailed, isTrue);
    expect(tester.takeException(), isStateError);
    await tester.startMatch(white: const StockfishOpponent(3), black: const StockfishOpponent(4));
    engine.isObedient = false;
    await tester.pump(const Duration(minutes: 1));
    expect(tester.hasFailed, isTrue);
    expect(tester.takeException(), isA<TimeoutException>());
    await tester.startMatch(white: const StockfishOpponent(3), black: const StockfishOpponent(4));
    engine.die();
    await tester.watchOneMove();
    expect(tester.hasFailed, isTrue);
    // That is about the engine, and says nothing about the game.
    expect(await tester.takeTold(), ['error: EngineException, the engine: It ended unexpectedly']);
    tester.play.close();
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('a download that is missing in a match is only one that nobody wanted', (
    tester,
  ) async {
    await tester.openCounted(downloads: FakeDownloads());
    await tester.startMatch();
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Not now'));
    expect(tester.hasFailed, isTrue);
    // The app says that wherever it asks for a download. It does not say what for.
    expect(await tester.takeTold(), ['app:download_finish {download: maia, outcome: refused}']);
    tester.play.close();
    await tester.pumpAndSettle();
  });
}
