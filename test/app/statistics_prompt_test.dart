import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/statistics/statistics.dart';

import '../support/app.dart';
import '../support/downloads.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/post_hog.dart';
import '../support/updates.dart';

const _question = 'May RookLab count what you use?';
const _yes = 'Yes, count it';
const _no = 'No, thank you';

void main() {
  late FakePostHog postHog;
  late FakeSite site;
  setUp(() {
    postHog = FakePostHog();
    site = FakeSite();
  });

  Future<void> start(WidgetTester tester, {bool hasKey = true}) =>
      tester.startApp(onBoard: false, postHog: hasKey ? postHog : null, overrides: site.overrides);

  Consent consentIn(WidgetTester tester) => tester.container().read(statisticsProvider);

  Future<void> openPuzzle(WidgetTester tester) async {
    await tester.openScreen('Training');
    await tester.tapAndSettle(find.text('Puzzles'));
    await tester.letOtherSideMove();
  }

  Future<void> stopTraining(WidgetTester tester) =>
      tester.tapAndSettle(find.byTooltip('Stop training'));

  Future<void> solvePuzzle(WidgetTester tester) async {
    await openPuzzle(tester);
    await tester.solve();
    await stopTraining(tester);
  }

  Future<void> goBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'asks when the user comes back from something that was of use, and counts after a yes',
    (tester) async {
      await start(tester);
      await openPuzzle(tester);
      await stopTraining(tester);
      expect(find.byType(TrainingScreen), findsOneWidget);
      expect(find.text(_question), findsNothing, reason: 'nothing was solved yet');

      await openPuzzle(tester);
      await tester.solve();
      expect(find.text(_question), findsNothing, reason: 'they are still busy');
      await stopTraining(tester);
      expect(find.text(_question), findsOneWidget);
      await tester.pump(const Duration(days: 1));
      expect(postHog.requests, isEmpty);
      expect(savedTexts, isNot(contains('statistics.json')));

      await tester.tapAndSettle(find.text(_yes));
      expect(find.text(_question), findsNothing);
      expect(consentIn(tester), isA<Allowed>());
      await tester.pump(const Duration(seconds: 10));
      expect(postHog.told, [
        'app:statistics_allow {asked_after: puzzles, progress: nothing, days_of_use: 1-6}',
        'app:visit_start',
      ]);

      await solvePuzzle(tester);
      expect(find.text(_question), findsNothing);
    },
  );

  testWidgets('never asks again after a no', (tester) async {
    await start(tester);
    await solvePuzzle(tester);
    await tester.tapAndSettle(find.text(_no));
    expect(consentIn(tester), isA<Refused>());

    await solvePuzzle(tester);
    expect(find.text(_question), findsNothing);
    await start(tester);
    await solvePuzzle(tester);
    expect(find.text(_question), findsNothing);
    expect(consentIn(tester), isA<Refused>());
    await tester.pump(const Duration(days: 1));
    expect(postHog.requests, isEmpty);
  });

  testWidgets('takes going back for a no, and nothing else', (tester) async {
    await start(tester);
    await solvePuzzle(tester);
    // It cannot be closed by a tap beside it.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text(_question), findsOneWidget);
    expect(consentIn(tester), isA<NotAsked>());
    await goBack(tester);
    expect(find.text(_question), findsNothing);
    expect(consentIn(tester), isA<Refused>());
  });

  testWidgets('makes both answers as easy', (tester) async {
    await start(tester);
    await solvePuzzle(tester);
    final [no, yes] = [
      for (final answer in [_no, _yes])
        tester.widget<Material>(
          find.descendant(
            of: find.widgetWithText(FilledButton, answer),
            matching: find.byType(Material),
          ),
        ),
    ];
    expect(no.color, yes.color);
    expect(no.textStyle, yes.textStyle);
    expect(
      tester.getSize(find.widgetWithText(FilledButton, _no)).height,
      tester.getSize(find.widgetWithText(FilledButton, _yes)).height,
    );
    await tester.tapAndSettle(find.text('Everything that is counted'));
    expect('${site.opened.single}', 'https://rooklab.mansour.co.nz/privacy.html#statistics');
    expect(find.text(_question), findsOneWidget);
    await tester.tapAndSettle(find.text(_no));
  });

  testWidgets('asks after a game, once it is put away', (tester) async {
    await start(tester);
    await tester.openScreen('Play');
    final play = tester.container().read(playProvider.notifier);
    await tester.container().read(playFeedbackProvider.notifier).select(false);
    void begin() => play.start(
      const GameSetup(opponent: MaiaOpponent(1500), side: Side.white, timeControl: null),
      userName: 'You',
    );

    begin();
    await tester.pumpAndSettle();
    await tester.chooseFromMenu('New game');
    expect(find.text(_question), findsNothing, reason: 'nothing was played');

    begin();
    await tester.pumpAndSettle();
    await tester.tapMoves(['e2e4']);
    await tester.letOtherSideMove();
    play.resign();
    await tester.pumpAndSettle();
    expect(find.text('You lost'), findsOneWidget);
    expect(find.text(_question), findsNothing, reason: 'they want to look at it');
    await tester.tapAndSettle(find.byTooltip('New game'));
    expect(find.text(_question), findsOneWidget);
    await tester.tapAndSettle(find.text(_yes));
    await tester.pump(const Duration(seconds: 10));
    expect(postHog.told.first, startsWith('app:statistics_allow {asked_after: play'));
  });

  testWidgets('asks after a report', (tester) async {
    await start(tester);
    tester.addOperaGame();
    await tester.openScreen('Games');
    await tester.tapAndSettle(find.byTooltip('Other games'));
    expect(find.text(_question), findsNothing);
    await tester.tapAndSettle(find.text('Paul Morphy'));
    await tester.tapAndSettle(find.byTooltip('Back to the games'));
    expect(find.text(_question), findsNothing, reason: 'there may be another game to look at');
    await tester.tapAndSettle(find.byTooltip('Back to the players'));
    expect(find.text(_question), findsOneWidget);
    await goBack(tester);
  });

  testWidgets('asks after the engine was of use on the board', (tester) async {
    await start(tester);
    await tester.openScreen('Training');
    await tester.openBoard();
    await tester.container().read(engineIsOnProvider.notifier).select(true);
    await tester.pumpAndSettle();
    engine.report(12, ['cp 20 pv e2e4', 'cp 10 pv d2d4', 'cp 0 pv c2c4']);
    await tester.pumpAndSettle();
    expect(find.text(_question), findsNothing);
    await tester.tapAndSettle(find.byTooltip('Back to where you were'));
    expect(find.text(_question), findsOneWidget);
    await goBack(tester);
  });

  testWidgets('waits for another time if something else is asked', (tester) async {
    await tester.startApp(
      onBoard: false,
      postHog: postHog,
      downloads: FakeDownloads({...Download.of(DownloadGroup.puzzles)}),
    );
    await openPuzzle(tester);
    await tester.solve();
    tester.container().read(wantedDownloadsProvider.notifier).ask(Download.stockfish).ignore();
    await stopTraining(tester);
    expect(find.text('Download Stockfish'), findsOneWidget);
    expect(find.text(_question), findsNothing);
    await tester.tapAndSettle(find.text('Not now'));
    expect(find.text(_question), findsNothing);
    expect(consentIn(tester), isA<NotAsked>());
    await openPuzzle(tester);
    await stopTraining(tester);
    expect(find.text(_question), findsOneWidget);
    await goBack(tester);
  });

  testWidgets('has nothing to ask in a build without a key', (tester) async {
    await start(tester, hasKey: false);
    await solvePuzzle(tester);
    expect(find.text(_question), findsNothing);
    expect(consentIn(tester), isA<NoStatistics>());
  });

  testWidgets('is not answered by a key that was meant for something else', (tester) async {
    await start(tester);
    await solvePuzzle(tester);
    for (final key in [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.escape,
    ]) {
      await tester.pressKey(key);
      expect(find.text(_question), findsOneWidget, reason: key.keyLabel);
      expect(consentIn(tester), isA<NotAsked>(), reason: key.keyLabel);
    }
    await tester.tapAndSettle(find.text(_no));
  }, variant: windows);
}
