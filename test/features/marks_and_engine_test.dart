// What the user chooses for the engine also holds when it looks for the best move of the other side.

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/engine.dart';
import '../support/engine_options.dart';
import '../support/games.dart';

const _own = OwnEngine(path: 'D:/some.exe', name: 'Some engine', computer: 'this computer');

/// Chess960 without castling once the king has moved.
const _chess960 = '4k3/8/8/8/8/8/8/1R1K4 w B - 0 1';

/// Wants to see the best move of the other side everywhere, besides what [others] say.
void _store([Map<PreferenceKey, String> others = const {}]) => storePreferences({
  PreferenceKey.threatIsShown.storageKey: 'shown',
  PreferenceKey.markPlaces.storageKey: MarkPlace.values.map((place) => place.name).join(','),
  for (final MapEntry(:key, :value) in others.entries) key.storageKey: value,
});

extension on WidgetTester {
  /// The best move of the other side, on the board.
  String? get threat =>
      switch (widget<BoardView>(find.byType(BoardView)).marks.moves.singleOrNull) {
        (:final from, :final to, color: _) => '${from.name}${to.name}',
        null => null,
      };

  Future<void> answer(FakeEngine engine, String move, {String score = 'cp 20'}) async {
    engine
      ..report(14, ['$score pv $move'])
      ..finish(move);
    await pumpAndSettle();
  }

  Future<void> openReport() async {
    await openAt(gameLocation(addOperaGame()));
    await pumpAndSettle();
  }

  /// Hides the app, or brings it back.
  Future<void> changeVisibility({required bool isShown}) async {
    const states = [
      AppLifecycleState.resumed,
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ];
    (isShown ? states.reversed : states).forEach(binding.handleAppLifecycleStateChanged);
    await pump();
    if (isShown) await pumpAndSettle();
  }
}

const _search = 'go depth 14 movetime 1500';

void main() {
  group('on the analysis board', () {
    late FakeComputer computer;

    Future<void> start(WidgetTester tester, {Map<PreferenceKey, String> others = const {}}) async {
      computer = FakeComputer();
      _store({PreferenceKey.ownEngine: _own.write(), PreferenceKey.engineIsOn: 'on', ...others});
      await tester.startApp(screen: Screens.desktop, overrides: computer.overrides);
    }

    testWidgets('it comes from the same engine as the lines', variant: windows, (tester) async {
      final stockfish = engine = FakeEngine();
      await start(tester);
      expect(computer.running!.go, _search);
      await tester.answer(computer.running!, 'e7e5');
      expect(tester.threat, 'e7e5');
      expect(find.text('Threat: e5'), findsOneWidget);
      expect(computer.running!.go, 'go depth 20');
      // Nobody has started that.
      expect(engine, same(stockfish));
    });

    testWidgets('it stays when that engine fails', variant: windows, (tester) async {
      await start(tester);
      computer.running!.die();
      await tester.pumpAndSettle();
      expect(find.textContaining('Stockfish has taken over'), findsOneWidget);
      expect(find.text('Looking for the threat…'), findsOneWidget);
      expect(engine.go, _search);
      await tester.answer(engine, 'e7e5');
      expect(tester.threat, 'e7e5');
      expect(engine.go, 'go depth 20');
    });

    testWidgets('it is found again when another engine takes over', variant: windows, (
      tester,
    ) async {
      await start(tester);
      await tester.answer(computer.running!, 'a7a6');
      expect(tester.threat, 'a7a6');
      computer.running!.die();
      await tester.pumpAndSettle();
      expect(tester.threat, isNull);
      await tester.answer(engine, 'e7e5');
      expect(tester.threat, 'e7e5');
    });

    testWidgets('both come from Stockfish if the other does not know the rules', variant: windows, (
      tester,
    ) async {
      await start(tester);
      for (final (played, answer) in [
        (<String>[], 'e8d8'),
        (['d1d2'], 'b1b2'),
        (['d1d2', 'e8e7'], 'e7d8'),
      ]) {
        await tester.show(gameFrom(_chess960, played));
        expect(engine.go, _search, reason: '$played');
        await tester.answer(engine, answer);
        expect(tester.threat, answer);
        expect(engine.go, 'go depth 20', reason: '$played');
      }
      expect(find.textContaining('taken over'), findsNothing);
    });

    testWidgets('a won ending from the tablebases is a move, and no number', variant: windows, (
      tester,
    ) async {
      await start(
        tester,
        others: {PreferenceKey.ownEngine: '', PreferenceKey.tablebaseFolder: 'D:/tablebases'},
      );
      await tester.show(gameFrom('8/8/8/4k3/8/8/8/KQ6 b - - 0 1'));
      await tester.answer(engine, 'b1b5', score: 'cp 20000');
      expect(tester.threat, 'b1b5');
      expect(find.text('Threat: ♛b5+'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(BoardView)).label,
        contains('Best move of the other side: queen b5, check'),
      );
      await tester.answer(engine, 'e5d4', score: 'cp -20000');
      expect(find.textContaining('200'), findsNothing);
      // The lines look into them too.
      expect(engine.commands.where((it) => it.contains('SyzygyProbeLimit')), isEmpty);
    });
  });

  testWidgets('in a report it comes from Stockfish, without tablebases', variant: windows, (
    tester,
  ) async {
    final computer = FakeComputer();
    _store({PreferenceKey.ownEngine: _own.write(), PreferenceKey.tablebaseFolder: 'D:/tablebases'});
    await tester.startApp(screen: Screens.desktop, onBoard: false, overrides: computer.overrides);
    await tester.openReport();
    expect(engine.go, _search);
    expect(engine.commands, contains('setoption name SyzygyProbeLimit value 0'));
    await tester.answer(engine, 'e7e5');
    expect(tester.threat, 'e7e5');
    expect(computer.running, isNull);
  });

  testWidgets('it takes no more than the user allows', (tester) async {
    _store({PreferenceKey.engineNodes: '100000', PreferenceKey.savesPower: 'on'});
    await tester.startApp();
    expect(engine.go, '$_search nodes 100000');
    expect(engine.commands, contains('setoption name Threads value 1'));
    await tester.openReport();
    expect(engine.go, '$_search nodes 100000');
  });

  group('while nobody sees the board', () {
    for (final (:place, :open) in [
      (place: 'the board', open: (WidgetTester tester) => tester.openBoard()),
      (place: 'a report', open: (WidgetTester tester) => tester.openReport()),
    ]) {
      testWidgets('a phone does not look for it: $place', (tester) async {
        _store();
        await tester.startApp(onBoard: false);
        await open(tester);
        expect(engine.isSearching, isTrue);
        await tester.changeVisibility(isShown: false);
        expect(engine.isSearching, isFalse);
        await tester.changeVisibility(isShown: true);
        expect(engine.isSearching, isTrue);
        await tester.answer(engine, 'e7e5');
        expect(tester.threat, 'e7e5');
      });

      testWidgets('a computer does, unless the user minds: $place', variant: windows, (
        tester,
      ) async {
        _store();
        await tester.startApp(screen: Screens.desktop, onBoard: false);
        await open(tester);
        await tester.changeVisibility(isShown: false);
        expect(engine.isSearching, isTrue);
        await tester.changeVisibility(isShown: true);

        await tester.container().read(thinksWhileHiddenProvider.notifier).select(false);
        await tester.pumpAndSettle();
        expect(engine.isSearching, isTrue);
        await tester.changeVisibility(isShown: false);
        expect(engine.isSearching, isFalse);
        await tester.changeVisibility(isShown: true);
        expect(engine.isSearching, isTrue);
      });
    }
  });
}
