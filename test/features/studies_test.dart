import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/scan/scan_screen.dart';
import 'package:rooklab/features/sheet/sheet_screen.dart';
import 'package:rooklab/features/studies/studies_screen.dart';
import 'package:rooklab/features/studies/study_tile.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/study_training.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/exercises.dart';
import '../support/games.dart';

/// Mate in one, and the only move.
const _mateInOne = '6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1';
const _pawnEnding = '4k3/8/4K3/4P3/8/8/8/8 w - - 0 1';

void main() {
  List<Study> all(WidgetTester tester) => tester.container().read(studiesProvider);
  Studies studies(WidgetTester tester) => tester.container().read(studiesProvider.notifier);
  Folders folders(WidgetTester tester) => tester.container().read(foldersProvider.notifier);
  BoardController board(WidgetTester tester) =>
      tester.container().read(boardControllerProvider.notifier);

  String location(WidgetTester tester) =>
      tester.container().read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  String add(
    WidgetTester tester,
    String name,
    String game, {
    Side side = Side.white,
    CardKind? cards,
    String? folder,
    Set<String> tags = const {},
    StudyGoal? goal,
  }) {
    final id = studies(tester).add(
      name: name,
      game: readGame(game).game,
      side: side,
      cards: cards,
      folder: folder,
      tags: tags,
    );
    if (goal != null) studies(tester).change(id, (study) => study.copyWith(goal: goal));
    return id;
  }

  List<String> namesInOrder(WidgetTester tester) => [
    for (final tile in tester.widgetList<StudyTile>(find.byType(StudyTile))) tile.study.name,
  ];

  /// What scrolls on a page that also has fields for text.
  final page = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;

  /// What the engine says as soon as it is asked.
  Future<void> answer(WidgetTester tester, String line) async {
    for (var i = 0; i < 20 && !engine.isSearching; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(engine.isSearching, isTrue, reason: 'Nobody has asked the engine.');
    engine
      ..report(18, [line])
      ..finish(line.split(' pv ').last.split(' ').first);
    await tester.pumpAndSettle();
  }

  group('the board', () {
    testWidgets('keeps every change in the study that is open', (tester) async {
      await tester.startApp(screen: Screens.desktop, onBoard: false);
      await tester.openAt('/training/studies');
      expect(find.textContaining('Here you keep what you want to learn'), findsOneWidget);

      await tester.tapAndSettle(find.text('New'));
      await tester.tapAndSettle(find.text('From the starting position'));
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Italian');
      await tester.enterText(find.widgetWithText(TextField, 'Tags'), 'open games,  white ,');
      await tester.ensureVisible(find.text('Your move in each position'));
      await tester.tapAndSettle(find.text('Your move in each position'));
      await tester.tapAndSettle(find.text('Save'));
      expect(location(tester), '/board');
      final study = all(tester).single;
      expect((study.name, study.cards), ('Italian', CardKind.opening));
      expect(study.tags, {'open games', 'white'});

      await tester.tapMoves(['e2e4', 'e7e5', 'g1f3']);
      expect(writePgn(all(tester).single.game), contains('1. e4 e5 2. Nf3'));
      board(tester).undo();
      expect(writePgn(all(tester).single.game), isNot(contains('Nf3')));

      // Another game on the board has nothing to do with it, and undo leads back.
      board(tester).newGame();
      await tester.pumpAndSettle();
      await tester.tapMoves(['d2d4']);
      expect(find.text('Italian'), findsNothing);
      expect(writePgn(all(tester).single.game), contains('1. e4 e5'));
      board(tester)
        ..undo()
        ..undo();
      await tester.pumpAndSettle();
      expect(find.text('Italian'), findsOneWidget);
      board(tester)
        ..redo()
        ..undo();
      await tester.tapMoves(['b1c3']);
      expect(writePgn(all(tester).single.game), contains('1. e4 e5 2. Nc3'));

      // It is still the study when the app is opened again.
      await tester.startApp(screen: Screens.desktop);
      expect(find.text('Italian'), findsOneWidget);
      await tester.tapAndSettle(find.text('Italian'));
      expect(location(tester), '/training/studies/study/${study.id}');
      await tester.scrollUntilVisible(find.text('Delete'), 200, scrollable: page);
      await tester.tapAndSettle(find.text('Delete'));
      expect(all(tester), isEmpty);
      await tester.openBoard();
      expect(find.text('Italian'), findsNothing);
      await tester.tapMoves(['g8f6']);
      expect(all(tester), isEmpty);
    });

    testWidgets('has a hint below the tags that large text does not cut off', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.startApp(screen: Screens.smallPhone);
      await tester.openAt('/board');
      await tester.chooseFromMenu('Keep as a study');
      final hint = tester.renderObject<RenderParagraph>(find.text('With commas between them'));
      expect(hint.didExceedMaxLines, isFalse);
      expect(hint.size.height, hint.getMaxIntrinsicHeight(hint.size.width));
    });

    testWidgets('can become a study', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.show(readGame('[White "Lasker"]\n[Black "Bauer"]\n\n1. f4 d5 2. e3').game);
      await tester.pressKey(LogicalKeyboardKey.keyS, [LogicalKeyboardKey.control]);
      expect(find.widgetWithText(TextField, 'Lasker – Bauer'), findsOneWidget);
      await tester.tapAndSettle(find.text('Cancel'));
      expect(all(tester), isEmpty);

      await tester.runAsync(() => tester.container().read(openingBookProvider.future));
      // Without players there is where it is from, such as a page of a book, or the opening.
      for (final (text, name) in [
        (
          '[Event "Endings for everyone, page 2"]\n[FEN "$_pawnEnding"]\n\n*',
          'Endings for everyone, page 2',
        ),
        ('1. e4 e5 2. Nf3 Nc6 3. Bb5', 'Ruy Lopez'),
      ]) {
        await tester.show(readGame(text).game);
        await tester.chooseFromMenu('Keep as a study');
        // The names of the openings were read in real time, so waiting for them takes some too.
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, name), findsOneWidget);
        await tester.tapAndSettle(find.text('Cancel'));
      }

      await tester.show(readGame('[White "Lasker"]\n[Black "Bauer"]\n\n1. f4 d5 2. e3').game);
      await tester.chooseFromMenu('Keep as a study');
      await tester.tapAndSettle(find.text('As Black').last);
      await tester.tapAndSettle(find.text('No folder'));
      await tester.tapAndSettle(find.text('New folder'));
      await tester.enterText(find.widgetWithText(TextField, 'Name of the folder'), 'Attacks');
      await tester.tapAndSettle(find.text('Save').last);
      await tester.tapAndSettle(find.text('Save'));
      final study = all(tester).single;
      expect((study.name, study.side), ('Lasker – Bauer', Side.black));
      expect(tester.container().read(foldersProvider)[study.folder]!.name, 'Attacks');
      expect(tester.container().read(boardControllerProvider).study, study.id);

      // Then there is nothing more to keep, and the same keys lead to its page.
      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('Keep as a study'), findsNothing);
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.openBoard();
      await tester.pressKey(LogicalKeyboardKey.keyS, [LogicalKeyboardKey.control]);
      expect(location(tester), '/training/studies/study/${study.id}');
    });

    testWidgets('can become a study with the Enter key, and gets a name if it has none', (
      tester,
    ) async {
      await tester.startApp();
      await tester.show(readGame('4k3/8/4K3/4P3/8/8/8/8 b - - 0 1').game);
      await tester.chooseFromMenu('Keep as a study');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextField, 'Name'));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(all(tester).single.name, 'Black to move');
    });

    testWidgets('helps to build up an opening', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      final id = add(tester, 'King pawn', '1. e4', cards: CardKind.opening);
      tester.container().read(boardControllerProvider.notifier);
      await tester.openAt('/training/studies');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.tapAndSettle(find.text('King pawn'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await tester.pumpAndSettle();
      expect(all(tester).single.openedAt, isNotNull);

      board(tester).toEnd();
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.textContaining('answers that people play'));
      final start = studies(tester).find(id)!.game.start;
      expect(start.children.single.children.length, inInclusiveRange(3, 5));
      expect(tester.container().read(boardControllerProvider).game.line, 'e4');
      expect(find.textContaining('answers that people play'), findsNothing);

      // The most frequent answer comes first.
      await tester.tapAndSettle(find.textContaining('Next without your answer'));
      final game = tester.container().read(boardControllerProvider).game;
      expect(game.moves, hasLength(2));
      expect(game.position.turn, Side.white);
      expect(find.textContaining('% covered'), findsOneWidget);

      await tester.tapAndSettle(find.text('Train'));
      expect(location(tester), '/training/studies/train');
    });
  });

  group('a solution', () {
    testWidgets('is worked out and added', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.show(readGame('6k1/R4ppp/8/8/8/8/8/1R4K1 w - - 0 1').game);
      await tester.chooseFromMenu('Work out the solution');
      await tester.tapAndSettle(find.text('Quick'));
      // Two answers, and two moves.
      await tester.tapAndSettle(find.text('2').first);
      await tester.tapAndSettle(find.text('2').last);
      await tester.tap(find.text('Begin'));
      await tester.pump();
      expect(find.text('Looking at the first position…'), findsOneWidget);
      await answer(tester, 'mate 1 pv b1b8');
      expect(find.text('Begin'), findsNothing);
      expect(tester.container().read(boardControllerProvider).game.tree, contains('Rb8#'));
      // It can be taken back.
      board(tester).undo();
      expect(tester.container().read(boardControllerProvider).game.start.children, isEmpty);
    });

    testWidgets('can be stopped', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.chooseFromMenu('Work out the solution');
      await tester.tap(find.text('Begin'));
      await tester.pump(const Duration(milliseconds: 100));
      // Nobody has to wait until the engine is through with the position.
      await tester.tapAndSettle(find.text('Stop, and keep what is there'));
      expect(find.text('Work out the solution'), findsNothing);
    });

    testWidgets('needs an engine', (tester) async {
      await tester.startApp(screen: Screens.desktop, downloads: FakeDownloads());
      await tester.chooseFromMenu('Work out the solution');
      await tester.tap(find.text('Begin'));
      // Something moves all the time, so this never settles.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.tapAndSettle(find.text('Not now'));
      expect(find.text('This needs Stockfish, which is not downloaded yet.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Cancel'));
    });
  });

  group('the list', () {
    testWidgets('has folders in folders, which can be changed and deleted', (tester) async {
      await tester.startApp(onBoard: false);
      final openings = folders(tester).add('Openings');
      final black = folders(tester).add('With Black', parent: openings);
      add(tester, 'Caro-Kann', '1. e4 c6', side: Side.black, folder: black);
      add(tester, 'Loose one', '1. d4');
      await tester.openAt('/training/studies');
      expect(namesInOrder(tester), ['Loose one']);
      expect(find.text('Not in a folder'), findsOneWidget);
      expect(find.text('1 study'), findsOneWidget);

      await tester.tapAndSettle(find.text('Openings'));
      await tester.tapAndSettle(find.text('With Black'));
      expect(namesInOrder(tester), ['Caro-Kann']);
      await tester.tapAndSettle(find.byTooltip('Back to Openings'));
      await tester.tapAndSettle(find.byTooltip('More: With Black'));
      await tester.tapAndSettle(find.text('Rename'));
      await tester.enterText(find.byType(TextField).last, 'As Black');
      await tester.tapAndSettle(find.text('Save'));
      expect(find.text('As Black'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('More: As Black'));
      await tester.tapAndSettle(find.text('Move'));
      // It cannot be moved into itself.
      expect(
        find.descendant(of: find.byType(AlertDialog), matching: find.text('As Black')),
        findsNothing,
      );
      await tester.tapAndSettle(find.text('No folder'));
      expect(tester.container().read(foldersProvider)[black]!.parent, isNull);

      await tester.tapAndSettle(find.byTooltip('Back to Studies'));
      await tester.tapAndSettle(find.byTooltip('More: As Black'));
      await tester.tapAndSettle(find.text('Delete'));
      expect(find.text('As Black'), findsNothing);
      expect(all(tester).map((it) => it.name), ['Loose one']);
      await tester.tapAndSettle(find.text('Undo'));
      expect(find.text('As Black'), findsOneWidget);
      expect(all(tester), hasLength(2));
    });

    testWidgets('can be searched and sorted', (tester) async {
      await tester.startApp(onBoard: false);
      final endings = folders(tester).add('Endings');
      add(tester, 'Beta', '1. e4', tags: {'Sicilian'});
      add(tester, 'alpha', '1. d4');
      final last = add(tester, 'Lucena', _pawnEnding, folder: endings);
      studies(tester).change(last, (it) => it.copyWith(openedAt: DateTime(2050)));
      await tester.openAt('/training/studies');
      final search = find.byType(TextField);
      Future<void> look(String text) async {
        await tester.enterText(search, text);
        await tester.pumpAndSettle();
      }

      await look('sici');
      expect(namesInOrder(tester), ['Beta']);
      await look('ENDINGS luc');
      expect(namesInOrder(tester), ['Lucena']);
      await look('nowhere');
      expect(find.text('Nothing found.'), findsOneWidget);
      await look('');
      expect(namesInOrder(tester), hasLength(2));

      await tester.tapAndSettle(find.text('Opened last'));
      await tester.tapAndSettle(find.text('By name'));
      expect(namesInOrder(tester), ['alpha', 'Beta']);
      await tester.tapAndSettle(find.text('By name'));
      await tester.tapAndSettle(find.text('Newest first'));
      await look('a');
      expect(namesInOrder(tester).toSet(), {'alpha', 'Beta', 'Lucena'});
    });

    testWidgets('can do something with several at once', (tester) async {
      final saved = <String, String>{};
      await tester.startApp(
        onBoard: false,
        overrides: [
          saveFileProvider.overrideWithValue((name, bytes) async {
            saved[name] = utf8.decode(bytes);
            return true;
          }),
        ],
      );
      final folder = folders(tester).add('Kept');
      for (final name in ['One', 'Two', 'Three']) {
        add(tester, name, '1. e4');
      }
      await tester.openAt('/training/studies');
      await tester.longPress(find.text('One'));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Two'));
      expect(find.text('2 selected'), findsOneWidget);
      // There is nothing to ask about these.
      expect(find.text('Train'), findsNothing);
      await tester.tapAndSettle(find.text('Save as a file'));
      expect(saved.keys, ['Studies.pgn']);
      expect(RegExp('1. e4').allMatches(saved.values.single), hasLength(2));
      expect(saved.values.single, allOf(contains('[Event "One"]'), contains('[Event "Two"]')));

      await tester.tapAndSettle(find.text('Move'));
      await tester.tapAndSettle(
        find.descendant(of: find.byType(AlertDialog), matching: find.text('Kept')),
      );
      expect(all(tester).map((it) => it.folder), [folder, folder, null]);
      expect(find.textContaining('selected'), findsNothing);

      await tester.tapAndSettle(find.text('Kept'));
      await tester.tapAndSettle(find.text('Choose studies'));
      await tester.tapAndSettle(find.text('One'));
      await tester.tapAndSettle(find.text('One'));
      await tester.tapAndSettle(find.byTooltip('Cancel'));
      await tester.tapAndSettle(find.text('Choose studies'));
      await tester.tapAndSettle(find.text('One'));
      await tester.tapAndSettle(find.text('Two'));
      await tester.tapAndSettle(find.text('Delete'));
      expect(all(tester).map((it) => it.name), ['Three']);
      await tester.tapAndSettle(find.text('Undo'));
      expect(all(tester), hasLength(3));
    });

    testWidgets('takes over files with many games', (tester) async {
      var files = [
        (
          name: 'endings.pgn',
          bytes: utf8.encode(
            '[White "Lucena"]\n\n1. e4 *\n\n[FEN "$_pawnEnding"]\n[SetUp "1"]\n\n1. Kd6 *',
          ),
        ),
      ];
      await tester.startApp(
        onBoard: false,
        overrides: [choosePgnFilesProvider.overrideWithValue(() async => files)],
      );
      await tester.openAt('/training/studies');
      Future<void> choose() async {
        await tester.tapAndSettle(find.text('New'));
        await tester.tapAndSettle(find.text('From files with many games'));
      }

      await choose();
      expect(find.text('Keep 2 studies'), findsOneWidget);
      await tester.ensureVisible(find.text('To reach a goal against the computer'));
      await tester.tapAndSettle(find.text('To reach a goal against the computer'));
      await tester.ensureVisible(find.text('Hold'));
      await tester.tapAndSettle(find.text('Hold'));
      await tester.ensureVisible(find.text('20 moves'));
      await tester.tapAndSettle(find.text('20 moves'));
      await tester.tapAndSettle(find.text('Save'));
      expect(all(tester).map((it) => it.name), ['Lucena', 'endings 2']);
      expect(
        all(tester).map((it) => it.goal),
        everyElement(const StudyGoal(GoalAim.hold, moves: 20)),
      );
      expect(find.text('2 studies added'), findsOneWidget);

      // A file can have as many games as it likes, but nobody can look after all of them.
      files = [(name: 'all.pgn', bytes: utf8.encode('[White "Lucena"]\n\n1. e4 *\n\n' * 1001))];
      await choose();
      await tester.tapAndSettle(find.text('Save'));
      expect(all(tester), hasLength(1002));
      expect(find.textContaining('The first 1000 games were added'), findsOneWidget);

      files = [(name: 'empty.pgn', bytes: Uint8List(0))];
      await choose();
      expect(find.text('There is no game in the file.'), findsOneWidget);
      files = [];
      await choose();
      expect(all(tester), hasLength(1002));
    });

    testWidgets('takes over a position as text, and makes folders', (tester) async {
      await tester.startApp(onBoard: false);
      await tester.openAt('/training/studies');
      await tester.tapAndSettle(find.text('New'));
      await tester.tapAndSettle(find.text('New folder'));
      await tester.enterText(find.byType(TextField).last, 'Endings');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Endings'));
      await tester.tapAndSettle(find.text('New'));
      await tester.tapAndSettle(find.text('From a position or a game'));
      await tester.enterText(find.byType(TextField).last, _pawnEnding);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Load').last);
      // What can be said about a goal comes into sight when somebody wants one.
      await tester.ensureVisible(find.text('To reach a goal against the computer'));
      await tester.tapAndSettle(find.text('To reach a goal against the computer'));
      expect(find.text('Checkmate').hitTestable(), findsOneWidget);
      await tester.tapAndSettle(find.text('Save'));
      expect(all(tester).single.name, 'White to move');
      expect(all(tester).single.goal.aim, GoalAim.win);
      await tester.openAt('/training/studies/study/${all(tester).single.id}');
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Key squares');
      await tester.openBoard();
      expect(location(tester), '/board');
      final folder = tester.container().read(foldersProvider).all.single;
      expect((all(tester).single.name, all(tester).single.folder), ('Key squares', folder.id));
    });
  });

  testWidgets('several studies can be trained and tagged at once', (tester) async {
    await tester.startApp(onBoard: false);
    for (final name in ['One', 'Two', 'Three']) {
      add(tester, name, '[FEN "$_mateInOne"]\n\n1. Ra8#', cards: CardKind.lines, tags: {'mate'});
    }
    await tester.openAt('/training/studies');
    Future<void> select() async {
      await tester.tapAndSettle(find.text('Choose studies'));
      await tester.tapAndSettle(find.text('One'));
      await tester.tapAndSettle(find.text('Two'));
    }

    await select();
    await tester.tapAndSettle(find.text('Add tags'));
    await tester.enterText(find.byType(TextField).last, 'back rank, mate');
    await tester.tapAndSettle(find.text('Save'));
    expect(find.text('mate, back rank'), findsNWidgets(2));

    await select();
    await tester.tapAndSettle(find.text('Train').last);
    expect(find.text('1 of 2'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Stop training'));
    expect(location(tester), '/training/studies');
  });

  testWidgets('says where the games of the user have left an opening', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    String pgn(int number, String moves, {String white = 'Ada', String black = 'Bob'}) =>
        '[Site "https://lichess.org/0000000$number"]\n[White "$white"]\n[Black "$black"]\n\n$moves';
    tester.library.add([
      for (final text in [
        pgn(1, '1. e4 e5 2. Bc4 1-0'),
        pgn(2, '1. e4 e5 2. Bc4 0-1'),
        pgn(3, '1. e4 c5 1/2-1/2'),
        // The side that is not studied, and a game that stayed in it.
        pgn(4, '1. e4 d5 0-1', white: 'Cleo', black: 'Ada'),
        pgn(5, '1. e4 e5 2. Nf3 1-0'),
      ])
        readGame(text).game,
    ]);
    tester.library.setUser('Ada', linkStart: 'https://lichess.org/');
    final id = add(tester, 'Open games', '1. e4 e5 2. Nf3', cards: CardKind.opening);
    await tester.openAt('/training/studies/study/$id');
    await tester.scrollUntilVisible(find.text('In your games'), 200, scrollable: page);
    await tester.scrollUntilVisible(
      find.textContaining('you have no answer'),
      200,
      scrollable: page,
    );
    expect(find.text('You played ♝c4 instead of ♞f3'), findsOneWidget);
    expect(find.text('After 1. e4 e5'), findsOneWidget);
    expect(find.text('2 games'), findsOneWidget);
    expect(find.text('c5 was played, and you have no answer'), findsOneWidget);
    expect(find.textContaining('d5 was played'), findsNothing);
    final own = find.text('You played ♝c4 instead of ♞f3');
    await tester.ensureVisible(own);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(own);
    expect(find.textContaining('Bob'), findsNWidgets(2));
    await tester.tapAndSettle(find.byTooltip('Close'));

    // The report of a game says it too.
    final game = tester.addOperaGame();
    tester.library.setSide(game, Side.white);
    final opera = add(tester, 'Scotch', '1. e4 e5 2. Nf3 d6 3. Bc4', cards: CardKind.opening);
    await tester.openAt('/games/other/game/$game');
    expect(find.textContaining('It has Bc4'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Open the study'));
    expect(location(tester), '/training/studies/study/$opera');
  });

  testWidgets('a picture can become a study', (tester) async {
    await tester.startApp(onBoard: false);
    await tester.openAt('/training/studies');
    await tester.tapAndSettle(find.text('New'));
    await tester.tapAndSettle(find.text('From a picture'));
    expect(find.byType(ScanScreen), findsOneWidget);
    await tester.tapAndSettle(find.byType(BackButton));
    expect(find.byType(StudiesScreen), findsOneWidget);
  });

  testWidgets('a folder becomes a sheet with exercises', (tester) async {
    await tester.startApp(onBoard: false);
    final folder = folders(tester).add('Mates');
    add(tester, 'One', '[FEN "$_mateInOne"]\n\n1. Ra8#', folder: folder);
    add(tester, 'Two', '[FEN "$_mateInOne"]\n\n1. Ra8#', folder: folder);
    add(tester, 'Other', '1. e4');
    await tester.openAt('/training/studies');
    await tester.tapAndSettle(find.byTooltip('More: Mates'));
    await tester.tapAndSettle(find.text('Make a sheet with exercises'));
    final sheet = tester.widget<SheetScreen>(find.byType(SheetScreen));
    expect(sheet.title, 'Mates');
    expect(sheet.entries.map((it) => it.title), ['One', 'Two']);
  });

  testWidgets('one study can be trained, printed and put on the board', (tester) async {
    await tester.startApp(onBoard: false);
    final id = add(tester, 'Back rank', '[FEN "$_mateInOne"]\n\n1. Ra8#', cards: CardKind.lines);
    Future<void> expectTraining() async {
      expect(find.text('Play the line. What is your first move?'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Stop training'));
      expect(location(tester), '/training/studies/study/$id');
    }

    Future<void> expectSheet() async {
      final sheet = tester.widget<SheetScreen>(find.byType(SheetScreen));
      expect(sheet.entries.map((it) => it.title), ['Back rank']);
      await tester.tapAndSettle(find.byTooltip('Close'));
    }

    await tester.openAt('/training/studies');
    await tester.tapAndSettle(find.byTooltip('More: Back rank'));
    await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Train'));
    await expectTraining();
    await tester.openAt('/training/studies');
    await tester.tapAndSettle(find.byTooltip('More: Back rank'));
    await tester.tapAndSettle(find.text('Make a sheet with exercises'));
    await expectSheet();
    await tester.tapAndSettle(find.text('Choose studies'));
    await tester.tapAndSettle(find.text('Back rank'));
    await tester.tapAndSettle(find.text('Print'));
    await expectSheet();

    await tester.openAt('/training/studies/study/$id');
    await tester.tapAndSettle(find.text('Train'));
    await expectTraining();
    await tester.scrollUntilVisible(find.text('Print'), 200, scrollable: page);
    await tester.tapAndSettle(find.text('Print'));
    await expectSheet();
    await tester.scrollUntilVisible(find.text('Open on the board'), -200, scrollable: page);
    await tester.ensureVisible(find.text('Open on the board'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Open on the board'));
    expect(location(tester), '/board');
    expect(tester.container().read(boardControllerProvider).study, id);
  });

  group('the page of a study', () {
    testWidgets('changes everything about it', (tester) async {
      await tester.startApp(screen: Screens.desktop, onBoard: false);
      final folder = folders(tester).add('Tactics');
      final id = add(tester, 'Back rank', '[FEN "$_mateInOne"]\n\n1. Ra8#');
      Study study() => studies(tester).find(id)!;
      await tester.openAt('/training/studies');
      await tester.tapAndSettle(find.byTooltip('More: Back rank'));
      await tester.tapAndSettle(find.text('Name, folder and cards'));

      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Weak back rank');
      await tester.enterText(find.widgetWithText(TextField, 'Tags'), 'mate, rook');
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), ' ');
      expect(study().name, 'Weak back rank');
      expect(study().tags, {'mate', 'rook'});
      await tester.tapAndSettle(find.text('No folder'));
      await tester.tapAndSettle(find.text('Tactics'));
      expect(study().folder, folder);
      await tester.tapAndSettle(find.text('As Black'));
      expect(study().side, Side.black);
      await tester.tapAndSettle(find.text('As White'));

      expect(find.text('Train'), findsNothing);
      await tester.tapAndSettle(find.text('Every line to its end'));
      expect(study().cards, CardKind.lines);
      await tester.scrollUntilVisible(find.text('1 new'), 200, scrollable: page);
      expect(find.text('1 new'), findsOneWidget);
      tester
          .container()
          .read(studyCardsProvider.notifier)
          .finish(tester.container().read(studyCardsProvider).of(id).single, isSolved: false);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Learn it anew'));
      await tester.tapAndSettle(find.text('Learn it anew'));
      expect(tester.container().read(studyCardsProvider).of(id).single.isNew, isTrue);
      expect(find.text('Learn it anew'), findsNothing);
      expect(find.text('Everything is new again'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(ListView))).clearSnackBars();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Delete'));
      await tester.tapAndSettle(find.text('Delete'));
      expect(location(tester), '/training/studies/folder/$folder');
      await tester.tapAndSettle(find.text('Undo'));
      expect(all(tester), hasLength(1));
      await tester.openAt('/training/studies/study/nothing');
      expect(find.text('This study is not there any more.'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back to Studies'));
      expect(location(tester), '/training/studies');
    });

    testWidgets('says if there is nothing to ask, and if the file cannot be saved', (tester) async {
      await tester.startApp(
        screen: Screens.desktop,
        onBoard: false,
        overrides: [
          saveFileProvider.overrideWithValue(
            (_, _) async => throw const FileSystemException('full'),
          ),
        ],
      );
      final id = add(tester, 'Empty', '1. e4', side: Side.black, cards: CardKind.lines);
      await tester.openAt('/training/studies/study/$id');
      await tester.scrollUntilVisible(find.text('Save as a file'), 200, scrollable: page);
      expect(find.textContaining('There is nothing to ask yet'), findsOneWidget);
      await tester.tapAndSettle(find.text('Save as a file'));
      expect(find.text('The file could not be saved.'), findsOneWidget);
      await tester.openAt('/training/studies/train?studies=$id');
      expect(find.textContaining('There is nothing to ask yet'), findsOneWidget);
      await tester.tapAndSettle(find.text('Finish'));
      expect(location(tester), '/training/studies/study/$id');
    });
  });

  group('the training', () {
    testWidgets('asks for lines and remembers how it went', (tester) async {
      await tester.startApp(onBoard: false);
      final folder = folders(tester).add('Tactics');
      add(
        tester,
        'Back rank',
        '[FEN "$_mateInOne"]\n\n1. Ra8#',
        cards: CardKind.lines,
        folder: folder,
      );
      add(tester, 'Spanish', '1. e4 e5 2. Nf3 Nc6 3. Bb5', cards: CardKind.oneLine, folder: folder);
      add(tester, 'Elsewhere', '1. d4', cards: CardKind.opening);
      await tester.openAt('/training/studies');
      expect(find.textContaining('3 new'), findsOneWidget);
      await tester.tapAndSettle(find.text('Tactics'));
      await tester.tapAndSettle(find.text('Train'));

      expect(find.text('Play the line. What is your first move?'), findsOneWidget);
      await tester.solve();
      await tester.tapAndSettle(find.text('Next'));
      await tester.solve();
      await tester.pressButton('Finish');
      expect(find.text('Done for now'), findsOneWidget);
      expect(find.text('You knew 2 of 2 at once.'), findsOneWidget);
      await tester.pressButton('Finish');
      expect(location(tester), '/training/studies/folder/$folder');
      expect(find.text('All learned for now'), findsWidgets);

      await tester.openAt('/training/studies');
      await tester.tapAndSettle(find.text('Train'));
      expect(find.text('What do you play here?'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Stop training'));
      expect(location(tester), '/training/studies');
    });

    testWidgets('asks for twenty at once, and goes on if the user wants to', (tester) async {
      await tester.startApp(onBoard: false);
      for (var number = 1; number <= 22; number++) {
        add(tester, 'Mate $number', '[FEN "$_mateInOne"]\n\n1. Ra8#', cards: CardKind.lines);
      }
      Future<void> solve(int count) async {
        for (var number = 1; number <= count; number++) {
          await tester.solve();
          await tester.pressButton(number == count ? 'Finish' : 'Next');
        }
      }

      await tester.openAt('/training/studies');
      await tester.tapAndSettle(find.text('Train'));
      await solve(20);
      expect(find.text('You knew 20 of 20 at once.'), findsOneWidget);
      await tester.pressButton('2 more');
      await tester.solve();
      await tester.tapAndSettle(find.byTooltip('Stop training'));
      expect(location(tester), '/training/studies');
      expect(find.textContaining('1 new'), findsWidgets);

      for (var number = 1; number <= 20; number++) {
        add(tester, 'Another $number', '[FEN "$_mateInOne"]\n\n1. Ra8#', cards: CardKind.lines);
      }
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Train'));
      await solve(20);
      await tester.pressButton('Enough for today');
      expect(location(tester), '/training/studies');
    });

    testWidgets('comes back with what is due today', (tester) async {
      await tester.startApp(onBoard: false);
      final id = add(tester, 'Back rank', '[FEN "$_mateInOne"]\n\n1. Ra8#', cards: CardKind.lines);
      final controller = tester.container().read(studyCardsProvider.notifier);
      controller.finish(tester.container().read(studyCardsProvider).of(id).single, isSolved: false);
      // As if that had been long ago.
      database.execute('UPDATE study_log SET done_at = done_at - 864000000');
      await tester.startApp(onBoard: false);
      expect(find.textContaining('1 card'), findsOneWidget);
      await tester.openAt('/training/today');
      await tester.solve();
      expect(
        tester.container().read(studyCardsProvider).of(id).single.isDueOn(DateTime.now()),
        isFalse,
      );
    });
  });

  group('a goal', () {
    Future<void> open(
      WidgetTester tester,
      String fen,
      StudyGoal goal, {
      Side side = Side.white,
    }) async {
      await tester.startApp(onBoard: false);
      final id = add(tester, 'Goal', fen, cards: CardKind.goal, goal: goal, side: side);
      await tester.openAt('/training/studies/train?studies=$id');
    }

    StudyCard card(WidgetTester tester) => tester.container().read(studyCardsProvider).all.single;

    testWidgets('is reached with a checkmate', (tester) async {
      await open(tester, _mateInOne, const StudyGoal(GoalAim.mate, moves: 3));
      expect(find.text('Checkmate the computer, in at most 3 moves.'), findsOneWidget);
      expect(find.text('Move 1 of 3'), findsOneWidget);
      await tester.tapMoves(['a1a8']);
      expect(find.textContaining('You have reached the goal!'), findsOneWidget);
      expect(card(tester).isNew, isFalse);
      await tester.tapAndSettle(find.text('Finish'));
      expect(find.text('You knew 1 of 1 at once.'), findsOneWidget);
    });

    testWidgets('is missed with a bad move, and can be tried again', (tester) async {
      await open(tester, _pawnEnding, const StudyGoal(GoalAim.win, moves: 3));
      await tester.tapMoves(['e6d6']);
      expect(find.text('The computer is thinking…'), findsOneWidget);
      await answer(tester, 'cp -300 pv e8d8');
      expect(find.text('Move 2 of 3'), findsOneWidget);
      // A hint is help.
      await tester.pump(kDoubleTapTimeout);
      await tester.tap(find.text('Hint'));
      await answer(tester, 'cp 300 pv e5e6');
      expect(find.textContaining('e5'), findsWidgets);
      await tester.tapMoves(['d6c6']);
      await answer(tester, 'cp 0 pv d8e7');
      expect(find.textContaining('After this move the goal is out of reach.'), findsOneWidget);
      await tester.pressButton('Try again');
      await tester.tapMoves(['e5e6']);
      await answer(tester, 'cp -300 pv d8e8');
      await tester.tapMoves(['e6e7']);
      await answer(tester, 'cp -900 pv e8f7');
      expect(find.textContaining('You have reached the goal, with help.'), findsOneWidget);
      expect(card(tester).stage.name, 'learning');
      await tester.tapAndSettle(find.text('Open on the board'));
      expect(location(tester), '/board');
    });

    testWidgets('is missed when the moves are over, or the game', (tester) async {
      await open(tester, _mateInOne, const StudyGoal(GoalAim.mate, moves: 1));
      await tester.tapMoves(['a1a7']);
      expect(find.textContaining('there is no checkmate'), findsOneWidget);
      await tester.openAt('/training/studies');
      studies(tester).delete(all(tester).single.id);

      // White takes the last pawn, and nobody can win.
      final id = add(
        tester,
        'Bare',
        '8/8/8/8/8/2k5/1p6/1K6 w - - 0 1',
        cards: CardKind.goal,
        goal: const StudyGoal(GoalAim.win, moves: 5),
        side: Side.black,
      );
      await tester.openAt('/training/studies/train?studies=$id');
      await answer(tester, 'cp 0 pv b1a2');
      await tester.tapMoves(['c3c2']);
      await answer(tester, 'cp -900 pv a2a3');
      await tester.tapMoves(['b2b1']);
      await tester.pumpAndSettle();
    });

    testWidgets('needs an engine', (tester) async {
      await tester.startApp(onBoard: false, downloads: FakeDownloads());
      final id = add(tester, 'Goal', _pawnEnding, cards: CardKind.goal);
      await tester.openAt('/training/studies/train?studies=$id');
      // It is asked for before the first move.
      await tester.tapAndSettle(find.text('Not now'));
      await tester.tapMoves(['e6d6']);
      expect(find.text('Playing on needs the engine, which is not there.'), findsOneWidget);
    });
  });
}
