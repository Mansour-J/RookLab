import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart' show MateScore, PawnScore;
import 'package:rooklab/features/board/analysis.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/engine_panel.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/score_words.dart';

import '../../support/app.dart';
import '../../support/chess.dart';

const _threeLines = [
  'cp 35 pv e2e4 e7e5 g1f3 b8c6',
  'cp 28 pv d2d4 d7d5 c2c4',
  'cp -120 pv g2g4 d7d5',
];

extension on WidgetTester {
  Future<void> turnEngineOn() => tapAndSettle(find.byIcon(Icons.memory));

  Future<void> report(int depth, List<String> lines) async {
    engine.report(depth, lines);
    await pumpAndSettle();
  }

  Shape? get arrow => widget<Chessboard>(find.byType(Chessboard)).shapes.singleOrNull;

  String get line => container().read(boardControllerProvider).game.line;
}

void main() {
  testWidgets('is off until it is wanted, and remembered', (tester) async {
    await tester.startApp();
    expect(find.byType(EnginePanel), findsNothing);
    await tester.turnEngineOn();
    expect(find.byType(EnginePanel), findsOneWidget);
    expect(find.text('Thinking…'), findsOneWidget);
    expect(engine.go, 'go depth 20');

    final first = engine;
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(first.isClosed, isFalse, reason: 'the container of the test keeps it');
    await tester.startApp();
    expect(find.byType(EnginePanel), findsOneWidget);

    await tester.turnEngineOn();
    expect(find.byType(EnginePanel), findsNothing);
    expect(engine.isClosed, isTrue);
  });

  testWidgets('shows its lines, its opinion and the best move', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    await tester.report(12, _threeLines);
    for (final text in ['+0.3', '−1.2', '1. e4', 'e5', '2. ♞f3', '1. g4', 'Equal', 'Depth 12']) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    expect(
      tester.arrow,
      isA<Arrow>()
          .having((arrow) => arrow.orig, 'orig', Square.e2)
          .having((arrow) => arrow.dest, 'dest', Square.e4),
    );

    await tester.report(13, ['mate 3 pv d2d4', ..._threeLines.skip(1)]);
    expect(find.text('White mates in 3'), findsOneWidget);
    expect(find.text('#3'), findsOneWidget);
    final bar = tester.widget<FractionallySizedBox>(
      find.descendant(of: find.byType(EvaluationBar), matching: find.byType(FractionallySizedBox)),
    );
    expect(bar.widthFactor, 1);
  });

  testWidgets('follows the game, and remembers what it said', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    await tester.report(20, _threeLines);
    engine.finish();
    await tester.tapMoves(['e2e4']);
    expect(engine.position, endsWith('moves e2e4'));
    expect(find.text('Thinking…'), findsOneWidget);
    expect(tester.arrow, isNull);
    final asked = engine.commands.length;

    await tester.tapAndSettle(find.byTooltip('Previous move'));
    expect(find.text('Depth 20'), findsOneWidget);
    expect(engine.commands.skip(asked), ['stop']);
  });

  testWidgets('plays a line up to the move that is tapped, and undoes it in one step', (
    tester,
  ) async {
    await tester.startApp();
    await tester.turnEngineOn();
    await tester.report(10, _threeLines);
    await tester.tapAndSettle(find.text('2. ♞f3'));
    expect(tester.line, 'e4 e5 Nf3');
    await tester.tapAndSettle(find.byTooltip('Undo'));
    expect(tester.line, '');
  });

  testWidgets('looks further when asked, and stops when told to', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    await tester.report(20, _threeLines);
    engine.finish();
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byTooltip('Look further ahead'));
    expect(engine.go, 'go infinite');
    // It has to get back to where it was first.
    await tester.report(3, _threeLines);
    expect(find.text('Depth 20'), findsOneWidget);
    await tester.report(21, _threeLines);
    expect(find.text('Depth 21'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Stop thinking'));
    expect(engine.isSearching, isFalse);
    expect(find.byTooltip('Look further ahead'), findsOneWidget);
  });

  testWidgets('has nothing to say when the game is over', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
    expect(find.text('The game is over.'), findsOneWidget);
    expect(engine.isSearching, isFalse);
    expect(tester.arrow, isNull);
  });

  testWidgets('rests while another screen is open or the app is hidden', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    expect(engine.isSearching, isTrue);
    await tester.openScreen('Settings');
    expect(engine.isSearching, isFalse);
    expect(engine.isClosed, isFalse);
    await tester.openBoard();
    expect(engine.isSearching, isTrue);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(engine.isSearching, isFalse);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(engine.isSearching, isTrue);
  });

  testWidgets('can be started again after it broke down', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    final broken = engine..die();
    await tester.pumpAndSettle();
    expect(find.text('The engine has stopped working.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Try again'));
    expect(engine, isNot(broken));
    expect(engine.isSearching, isTrue);
  });

  testWidgets('follows the settings', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    await tester.openScreen('Settings');
    final list = find.byType(Scrollable).last;
    Future<void> choose(String text) async {
      await tester.scrollUntilVisible(find.text(text), 200, scrollable: list);
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text(text));
    }

    await choose('∞');
    await choose('1');
    await choose('Arrow for the best move');
    await tester.openBoard();
    expect(engine.go, 'go infinite');
    expect(engine.commands, contains('setoption name MultiPV value 1'));
    await tester.report(5, _threeLines.take(1).toList());
    expect(find.text('1. e4'), findsOneWidget);
    expect(tester.arrow, isNull);
  });

  testWidgets('starts again with another share of the processor', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    final first = engine;
    final seen = <bool>[];
    final container = tester.container();
    container.listen(analysisProvider, (_, analysis) => seen.add(analysis.hasFailed));
    await container.read(enginePowerProvider.notifier).select(EnginePower.low);
    await tester.pumpAndSettle();
    expect(first.isClosed, isTrue);
    expect(engine.commands, contains('setoption name Threads value 1'));
    expect(engine.isSearching, isTrue);
    expect(seen, isNot(contains(true)));
  });

  testWidgets('works with the keyboard', variant: windows, (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.pressKey(LogicalKeyboardKey.keyB, [LogicalKeyboardKey.control]);
    expect(tester.line, '');
    await tester.pressKey(LogicalKeyboardKey.keyE, [LogicalKeyboardKey.control]);
    await tester.report(10, _threeLines);
    await tester.pressKey(LogicalKeyboardKey.keyB, [LogicalKeyboardKey.control]);
    expect(tester.line, 'e4');
  });

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    testWidgets('moves neither the board nor the buttons on a $name', (tester) async {
      await tester.startApp(screen: screen);
      await tester.tapMoves(['e2e4']);
      List<Rect> places() => [
        tester.getRect(find.byType(Chessboard)),
        tester.getRect(find.byTooltip('Next move')),
        tester.getRect(find.byIcon(Icons.memory)),
      ];
      final before = places();
      await tester.turnEngineOn();
      await tester.report(9, ['cp -30 pv e7e5', 'cp -20 pv c7c5', 'cp -10 pv e7e6']);
      expect(places(), before);
      // The best line is in sight, and so is the bar.
      final panel = tester.getRect(
        find.ancestor(of: find.byType(EnginePanel), matching: find.byType(SingleChildScrollView)),
      );
      expect(tester.getRect(find.text('1… e5')).bottom, lessThanOrEqualTo(panel.bottom));
      expect(tester.getSize(find.byType(EvaluationBar)).shortestSide, greaterThan(4));
      expect(tester.currentMove, 'e4');
    });
  }

  test('scores are written and explained', () {
    final l10n = AppLocalizationsEn();
    for (final (score, notation, words) in [
      (const PawnScore(0), '0.0', 'Equal'),
      (const PawnScore(-4), '0.0', 'Equal'),
      (const PawnScore(-60), '−0.6', 'Black is slightly better'),
      (const PawnScore(140), '+1.4', 'White is better'),
      (const PawnScore(-900), '−9.0', 'Black is winning'),
      (const MateScore(Side.black, 2), '#−2', 'Black mates in 2'),
      (const MateScore(Side.black, 0), '#', 'Checkmate'),
    ]) {
      expect(score.notation, notation);
      expect(score.inWords(l10n), words);
    }
  });
}
