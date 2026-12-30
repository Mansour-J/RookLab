import 'dart:io' show ProcessException;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart' show MateScore, PawnScore;
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/features/board/analysis.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/engine_panel.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/score_words.dart';
import 'package:rooklab/storage/preferences.dart';

import '../../support/app.dart';
import '../../support/chess.dart';
import '../../support/engine.dart';

const _threeLines = [
  'cp 35 pv e2e4 e7e5 g1f3 b8c6',
  'cp 28 pv d2d4 d7d5 c2c4',
  'cp -120 pv g2g4 d7d5',
];

extension on WidgetTester {
  Future<void> turnEngineOn() => tapAndSettle(find.widgetWithText(OutlinedButton, 'Engine'));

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

  testWidgets('is not asked about a position with too many pieces', (tester) async {
    storePreferences({PreferenceKey.threatIsShown.storageKey: 'shown'});
    await tester.startApp();
    await tester.turnEngineOn();
    final board = tester.container().read(boardControllerProvider.notifier);
    board.load(gameFrom('4k3/8/8/8/8/P7/PPPPPPPP/4K3 w - - 0 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('The engine cannot analyse that.'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('No threat here'), findsNothing);
    expect(engine.isClosed, isFalse);

    // The same engine goes on with the next position.
    board.load(Game());
    await tester.pump();
    expect(find.textContaining('The engine cannot analyse that.'), findsNothing);
    expect(find.text('The engine has stopped working.'), findsNothing);
    expect(engine.isSearching, isTrue);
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

  /// Minimises the window, or brings it back.
  Future<void> show(WidgetTester tester, {required bool isShown}) async {
    const states = [
      AppLifecycleState.resumed,
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ];
    for (final state in isShown ? states.reversed : states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
  }

  testWidgets('goes on in a hidden window, unless the user does not want that', variant: windows, (
    tester,
  ) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.turnEngineOn();
    await tester.report(12, _threeLines);
    await show(tester, isShown: false);
    expect(engine.isSearching, isTrue);
    // What it finds in the meantime is there later.
    engine.report(14, ['cp 40 pv d2d4', ..._threeLines.skip(1)]);
    await show(tester, isShown: true);
    await tester.pumpAndSettle();
    expect(find.text('Depth 14'), findsOneWidget);
    expect(engine.commands.where((command) => command.startsWith('go')), hasLength(1));

    await tester.container().read(thinksWhileHiddenProvider.notifier).select(false);
    await tester.pumpAndSettle();
    await show(tester, isShown: false);
    expect(engine.isSearching, isFalse);
    await show(tester, isShown: true);
    await tester.pumpAndSettle();
    expect(engine.isSearching, isTrue);
  });

  testWidgets('stops at the limits, and does not look at the same position twice', (tester) async {
    await tester.startApp();
    final container = tester.container();
    await container.read(engineNodesProvider.notifier).select(1000000);
    await container.read(savesPowerProvider.notifier).select(true);
    await tester.turnEngineOn();
    expect(engine.commands, contains('setoption name Threads value 1'));
    expect(engine.go, 'go depth 20 movetime 5000 nodes 1000000');
    await tester.report(17, _threeLines);
    engine.finish();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Look further ahead'), findsOneWidget);

    await tester.tapMoves(['e2e4']);
    expect(engine.position, endsWith('moves e2e4'));
    engine.commands.clear();
    await tester.tapAndSettle(find.byTooltip('Previous move'));
    expect(find.text('Depth 17'), findsOneWidget);
    expect(engine.commands.where((command) => command.startsWith('go')), isEmpty);

    // Looking further is still possible, for as long as somebody wants.
    await tester.tapAndSettle(find.byTooltip('Look further ahead'));
    expect(engine.go, 'go infinite');
    await tester.tapAndSettle(find.byTooltip('Stop thinking'));

    // With a higher limit there is more to find out.
    await container.read(engineNodesProvider.notifier).select(2000000);
    await tester.pumpAndSettle();
    expect(engine.go, 'go depth 20 movetime 5000 nodes 2000000');
  });

  testWidgets('says that a position is won when a tablebase knows it', (tester) async {
    await tester.startApp();
    await tester.turnEngineOn();
    await tester.report(12, ['cp 19987 pv e2e4', 'cp 12 pv d2d4', 'cp -20000 pv g2g4']);
    expect(find.text('White can force a win'), findsOneWidget);
    expect(find.text('+−'), findsOneWidget);
    expect(find.text('−+'), findsOneWidget);
    expect(find.textContaining('199'), findsNothing);
    final white = tester.getSize(
      find.descendant(
        of: find.byType(EvaluationBar),
        matching: find.byWidgetPredicate(
          (widget) => widget is ColoredBox && widget.color == EvaluationBar.white,
        ),
      ),
    );
    expect(white.longestSide, closeTo(tester.getSize(find.byType(EvaluationBar)).longestSide, 0.1));
  });

  group('of the user', () {
    late FakeEngine program;

    /// Starts the app with an engine that the user has added.
    Future<void> startWithOwn(
      WidgetTester tester, {
      List<String> options = const ['MultiPV type spin default 1 min 1 max 8'],
      bool isBroken = false,
    }) async {
      const own = OwnEngine(
        path: 'D:/engines/some.exe',
        name: 'Some engine 2.0',
        computer: 'this computer',
      );
      storePreferences({PreferenceKey.ownEngine.storageKey: own.write()});
      await tester.startApp(
        screen: Screens.desktop,
        overrides: [
          programConnectorProvider.overrideWithValue((path) async {
            if (isBroken) throw ProcessException(path, []);
            return program = FakeEngine(name: 'Some engine 2.0', options: options);
          }),
        ],
      );
      await tester.turnEngineOn();
    }

    testWidgets('has its own name, and says what it thinks', variant: windows, (tester) async {
      await startWithOwn(tester);
      expect(program.commands, contains('setoption name MultiPV value 3'));
      expect(program.go, 'go depth 20');
      program.report(9, _threeLines);
      await tester.pumpAndSettle();
      final name = tester.renderObject<RenderParagraph>(find.text('Some engine 2.0'));
      expect(name.didExceedMaxLines, isFalse);
      expect(find.text('Depth 9'), findsOneWidget);
      expect(find.text('1. g4'), findsOneWidget);
    });

    testWidgets('may know fewer moves than there is room for', variant: windows, (tester) async {
      await startWithOwn(tester, options: const []);
      program.report(9, _threeLines.take(1).toList());
      await tester.pumpAndSettle();
      expect(find.text('1. e4'), findsOneWidget);
      expect(tester.arrow, isNotNull);
    });

    testWidgets(
      'gives way to Stockfish when it breaks down, which is said once',
      variant: windows,
      (tester) async {
        await startWithOwn(tester);
        program.report(9, _threeLines);
        await tester.pumpAndSettle();
        program.die();
        await tester.pumpAndSettle();
        const message = 'Some engine 2.0 did not work, and Stockfish has taken over.';
        expect(find.text(message), findsOneWidget);
        expect(engine.isSearching, isTrue);
        // What the other one thought no longer counts.
        expect(find.text('Depth 9'), findsNothing);
        expect(find.text('Stockfish'), findsOneWidget);
        await tester.report(12, _threeLines);
        expect(find.text('Depth 12'), findsOneWidget);

        await tester.tapAndSettle(find.widgetWithText(SnackBarAction, 'Settings'));
        await tester.scrollUntilVisible(
          find.text('Try again'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text(message), findsOneWidget);
      },
    );

    testWidgets('gives way when it does not start', variant: windows, (tester) async {
      await startWithOwn(tester, isBroken: true);
      expect(find.textContaining('Stockfish has taken over'), findsOneWidget);
      expect(engine.isSearching, isTrue);
      // Another position does not start it again.
      await tester.tapMoves(['e2e4']);
      expect(engine.position, endsWith('moves e2e4'));
    });

    testWidgets('gives way when it talks nonsense', variant: windows, (tester) async {
      await startWithOwn(tester);
      program
        ..report(9, ['cp 30 pv e7e5', 'cp 20 pv a1a8', 'cp 10 pv hello'])
        ..finish('e7e5');
      await tester.pumpAndSettle();
      expect(find.textContaining('Stockfish has taken over'), findsOneWidget);
      expect(engine.isSearching, isTrue);
    });

    testWidgets('leaves Chess960 to Stockfish if it does not know it', variant: windows, (
      tester,
    ) async {
      await startWithOwn(tester);
      tester.container().read(boardControllerProvider.notifier).load(Game(Chess960.start(0)));
      await tester.pumpAndSettle();
      expect(engine.isSearching, isTrue);
      expect(find.text('Stockfish'), findsOneWidget);
      expect(find.textContaining('taken over'), findsNothing);
    });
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
    await tester.openAt('/settings/engine');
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
        tester.getRect(find.widgetWithText(OutlinedButton, 'Engine')),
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
      (const PawnScore(19999), '+−', 'White can force a win'),
      (const PawnScore(-19987), '−+', 'Black can force a win'),
      (const MateScore(Side.black, 2), '#−2', 'Black mates in 2'),
      (const MateScore(Side.black, 0), '#', 'Checkmate'),
    ]) {
      expect(score.notation, notation);
      expect(score.inWords(l10n), words);
    }
  });
}
