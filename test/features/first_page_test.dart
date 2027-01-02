// The first page: where a new user can start, and afterwards what is due and everything that can be trained.
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/widgets.dart' show Scrollable, ScrollableState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/entry_tile.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

import '../support/app.dart';
import '../support/contrast.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/puzzles.dart';
import '../support/roles.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

const _question = 'Where do you want to start?';

/// The titles on the first page, in order, and where they lead.
const _entries = {
  'Learn from your own games': '/training/games',
  'Puzzles': '/training/puzzles',
  'Puzzle sets': '/training/sets',
  'Streak': '/training/streak',
  'Storm': '/training/storm',
  'Explorer': '/training/openings',
  'Repertoire': '/training/repertoire',
  'Opening traps': '/training/traps',
  'Studies': '/training/studies',
  'Scan a board': '/training/scan',
  'Progress': '/training/progress',
};

extension on WidgetTester {
  Training get training => container().read(trainingProvider.notifier);
  String get location => container().read(routerProvider).state.uri.path;

  Finder tile(String title) => find.widgetWithText(EntryTile, title);

  void addRepertoire(String name, String moves) => container()
      .read(savedRepertoiresProvider.notifier)
      .add(name, Repertoire(Side.white, readGame(moves).game));

  void addSpaced(String name, {int due = 0, int fresh = 4, int inOneGo = 20}) {
    addSpacedSet(
      database,
      [for (var i = 0; i < due + fresh; i++) shortPuzzle('$name$i')],
      name: name,
      plan: SpacedPlan(inOneGo: inOneGo),
      log: {
        for (var i = 0; i < due; i++) '$name$i': [knew(9)],
      },
      now: DateTime.now(),
      id: name,
    );
    container().invalidate(spacedProvider);
  }

  void addWoodpecker() {
    addSet(database, [for (var i = 0; i < 4; i++) shortPuzzle('w$i')], now: DateTime.now());
    container().invalidate(woodpeckerProvider);
  }

  /// Something of everything that a row or the card can say.
  void addALot() {
    addManyGames(9);
    addSpaced('Mates and forks', due: 12, fresh: 30);
    addWoodpecker();
    addRepertoire('Queen’s pawn', '1. d4 *');
    training.addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'));
  }

  void addRun(RunKind kind, int score, {bool isOpen = false}) => RunTable(database).save((
    id: kind.name,
    kind: kind,
    score: score,
    highest: 1200,
    moves: 20,
    errors: 1,
    bestCombo: null,
    time: null,
    startedAt: DateTime.now(),
    open: isOpen ? '{}' : null,
  ), now: DateTime.now());

  void useLargeText() {
    platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(platformDispatcher.clearTextScaleFactorTestValue);
  }
}

void main() {
  group('for somebody who is new', () {
    testWidgets('asks where to start, and leads there', (tester) async {
      for (final (title, text, path) in [
        (
          'Learn from your own games',
          'Try again at the moments that decided them',
          '/training/games',
        ),
        ('Solve a puzzle', 'Finds your level in about ten', '/training/puzzles'),
        ('Play a game', 'Against Maia, which plays like people do', '/play'),
        ('Learn an opening', 'See what people play, and train your lines', '/training/openings'),
        ('Open the board', 'Analyse any game or position', '/board'),
      ]) {
        await tester.startApp(onBoard: false);
        expect(find.text(_question), findsOneWidget);
        expect(find.byType(EntryTile), findsNWidgets(5));
        // There is nothing that could be repeated yet, so nobody is told so.
        expect(find.textContaining('Nothing to repeat'), findsNothing);
        expect(find.text(text), findsOneWidget);
        await tester.tapAndSettle(find.text(title));
        expect(tester.location, path);
      }
    });

    for (final (what, add) in <(String, void Function(WidgetTester))>[
      ('games', (tester) => tester.addOperaGame()),
      (
        'a player',
        (tester) =>
            tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'rookie'),
      ),
      ('a set', (tester) => tester.addSpaced('Mixed')),
      ('a set for Woodpecker', (tester) => tester.addWoodpecker()),
      ('a repertoire', (tester) => tester.addRepertoire('Queen’s pawn', '1. d4 *')),
      (
        'an opening',
        (tester) => tester.training.addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3')),
      ),
      (
        'a puzzle that they tried',
        (tester) => tester.training.finishPuzzle(shortPuzzle('a'), isSolved: false),
      ),
      ('a run', (tester) => tester.addRun(RunKind.streak, 3)),
    ]) {
      testWidgets('not for somebody with $what', (tester) async {
        await tester.startApp(onBoard: false);
        add(tester);
        await tester.startApp(onBoard: false);
        expect(find.text(_question), findsNothing);
        expect(find.byType(EntryTile), findsNWidgets(_entries.length));
      });
    }
  });

  testWidgets('leads to everything, and everything looks the same', (tester) async {
    await tester.startApp(onBoard: false);
    tester.addOperaGame();
    await tester.pumpAndSettle();
    final tiles = tester.widgetList<EntryTile>(find.byType(EntryTile));
    expect(tiles.map((it) => it.title), _entries.keys);
    for (final MapEntry(key: title, value: path) in _entries.entries) {
      await tester.openAt('/training');
      await tester.tapAndSettle(tester.tile(title));
      expect(tester.location, path);
      await tester.letOtherSideMove();
    }
  });

  testWidgets('has the games of the user in one row, and nowhere else', (tester) async {
    await tester.startApp(onBoard: false);
    tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'rookie');
    tester.addManyGames(4);
    await tester.pumpAndSettle();
    expect(find.text('8 mistakes to repeat'), findsOneWidget);
    expect(find.textContaining('mistake'), findsOneWidget);
    expect(find.textContaining('8'), findsOneWidget);
    expect(find.textContaining('rookie'), findsNothing);
    expect(find.textContaining('game'), findsOneWidget);
    // What is due today does not have them either.
    expect(tester.container().read(duePartProvider(DuePart.withoutMistakes)), isEmpty);
    expect(find.text('Start'), findsNothing);
    expect(find.text('Nothing to repeat from sets or openings'), findsOneWidget);
    await tester.openAt('/training/today');
    expect(find.text('Nothing to repeat today. Well done!'), findsOneWidget);
  });

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    testWidgets('has room for everything on a $name', (tester) async {
      await tester.startApp(screen: screen, onBoard: false);
      expect(find.text('Open the board').hitTestable(), findsOneWidget);
      tester.addALot();
      await tester.pumpAndSettle();
      expect(find.text('Start').hitTestable(), findsOneWidget);
      expect(tester.tile('Learn from your own games').hitTestable(), findsOneWidget);
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      if (screen == Screens.smallPhone) {
        // Of the rest, a little may need a scroll.
        expect(tester.tile('Streak').hitTestable(), findsOneWidget);
      } else {
        expect(tester.tile('Progress').hitTestable(), findsOneWidget);
        expect(list.maxScrollExtent, 0);
      }
    });

    testWidgets('can be used with large text on a $name', (tester) async {
      tester.useLargeText();
      await tester.startApp(screen: screen, onBoard: false);
      await tester.ensureVisible(find.text('Open the board'));
      tester.addALot();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start'));
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(tester.tile('Progress'), 100, scrollable: list);
      await tester.ensureVisible(tester.tile('Progress'));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(tester.tile('Progress'));
      expect(tester.location, '/training/progress');
    });
  }

  testWidgets('what is due comes first, and beside the rest on a phone held sideways', (
    tester,
  ) async {
    await tester.startApp(onBoard: false);
    tester.addALot();
    for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
      tester.resizeTo(screen);
      await tester.pumpAndSettle();
      final start = tester.getRect(find.text('Start'));
      final games = tester.getRect(tester.tile('Learn from your own games'));
      expect(games.top, greaterThan(start.bottom), reason: name);
      // Three beside each other where there is room.
      final puzzles = tester.getRect(tester.tile('Puzzles'));
      final isBeside = screen == Screens.phoneSideways;
      expect(puzzles.left > start.right, isBeside, reason: name);
      expect(puzzles.top == games.top, !isBeside && screen.shortestSide > 600, reason: name);
      expect(tester.getRect(tester.tile('Puzzle sets')).top, puzzles.top, reason: name);
    }
  });

  testWidgets('the row of the sets says the same as the card', (tester) async {
    await tester.startApp(onBoard: false);
    tester
      ..addSpaced('First', due: 5, fresh: 20, inOneGo: 13)
      ..addSpaced('Second', due: 7, fresh: 20);
    await tester.pumpAndSettle();
    expect(find.text('12 to repeat'), findsOneWidget);
    expect(find.text('12 puzzles from your sets'), findsOneWidget);
    // Both sets have new ones, but Start goes on with those of one.
    expect(find.textContaining('Then 8 new ones, if you want', findRichText: true), findsOneWidget);
    expect(find.text('12 to repeat, 8 new'), findsOneWidget);
  });

  testWidgets('says how well the repertoires are prepared, or what is due', (tester) async {
    await tester.startApp(onBoard: false);
    tester.addOperaGame();
    await tester.pumpAndSettle();
    expect(find.text('What you play'), findsOneWidget);
    expect(find.text('What people play'), findsOneWidget);
    tester
        .container()
        .read(savedRepertoiresProvider.notifier)
        .add('Empty', Repertoire(Side.white, Game()));
    await tester.pumpAndSettle();
    expect(find.text('What you play'), findsOneWidget);
    tester.addRepertoire('Queen’s pawn', '1. d4 *');
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^\d+% covered$')), findsOneWidget);
    tester.addRepertoire('Ruy Lopez', '1. e4 e5 2. Nf3 Nc6 3. Bb5 *');
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^\d+ to \d+% covered$')), findsOneWidget);
    for (final saved in tester.container().read(savedRepertoiresProvider)) {
      for (final position in saved.repertoire.positions) {
        tester.training.finishPosition(position, isSolved: true);
      }
    }
    database.execute('UPDATE reviews SET due_at = 1');
    tester.training.refresh();
    await tester.pumpAndSettle();
    // Both begin in the same position, which is there once.
    expect(find.text('3 to repeat'), findsNWidgets(2));
  });

  testWidgets('says how the runs went', (tester) async {
    await tester.startApp(onBoard: false);
    tester
      ..addRun(RunKind.storm, 14)
      ..addRun(RunKind.streak, 6, isOpen: true);
    await tester.startApp(onBoard: false);
    expect(find.text('Your best: 14'), findsOneWidget);
    expect(find.text('Go on at 6'), findsOneWidget);
    expect(find.text('How you are doing'), findsOneWidget);
    tester.training.finishPuzzle(shortPuzzle('a'), isSolved: true);
    await tester.pumpAndSettle();
    expect(find.text('1 day in a row'), findsOneWidget);
  });

  testWidgets('a screen reader hears what each entry is, and that it is a button', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.startApp(onBoard: false);
    for (final page in ['at first', 'later']) {
      expect(tappableWithoutRole(tester), isEmpty, reason: page);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: page);
      await expectEnoughContrast(tester, reason: page);
      if (page == 'at first') tester.addALot();
      await tester.pumpAndSettle();
    }
    expect(
      tester.getSemantics(tester.tile('Learn from your own games')),
      isSemantics(label: 'Learn from your own games\n18 mistakes to repeat', isButton: true),
    );
    expect(tester.getSemantics(find.text('Train')), isSemantics(isHeader: true));
    semantics.dispose();
  });
}
