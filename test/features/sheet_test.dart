import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/sheets/paper.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/sheets/sheet_page.dart';
import 'package:rooklab/sheets/sheet_painter.dart';
import 'package:rooklab/sheets/sheet_settings.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/woodpecker.dart';

import '../support/app.dart';
import '../support/books.dart';
import '../support/own_puzzles.dart';
import '../support/puzzles.dart';
import '../support/sheets.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

void main() {
  /// The exercises and the options of each sheet that was made, and the names of the files.
  late List<(List<SheetEntry>, SheetOptions)> made;
  late List<String> files;
  late bool isCancelled;
  late Object? problem;
  setUp(() {
    made = [];
    files = [];
    isCancelled = false;
    problem = null;
  });

  Future<void> start(WidgetTester tester, {Size screen = Screens.phone}) => tester.startApp(
    screen: screen,
    onBoard: false,
    overrides: [
      makeSheetProvider.overrideWithValue((entries, options) async {
        made.add((entries, options));
        return utf8.encode('%PDF');
      }),
      saveFileProvider.overrideWithValue((name, bytes) async {
        if (problem case final problem?) throw problem;
        files.add(name);
        return !isCancelled;
      }),
    ],
  );

  Future<void> open(WidgetTester tester, List<SheetEntry> entries, {String? title}) async {
    tester.container().read(openSheetProvider)(entries, title: title);
    await tester.pumpAndSettle();
  }

  List<SheetPage> shown(WidgetTester tester) => [
    for (final paint in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
      if (paint.painter case SheetPainter(:final page)) page,
  ];

  Future<void> turn(WidgetTester tester, String label) async {
    final choice = find.widgetWithText(SwitchListTile, label);
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(choice);
  }

  final exercises = [entryOf(mateInOne), entryOf(backRank), entryOf(mateInOne)];

  for (final (name, screen) in [('phone', Screens.phone), ('desktop', Screens.desktop)]) {
    testWidgets('On a $name, the sheet is seen as it will be, and saved as a PDF', (tester) async {
      await start(tester, screen: screen);
      await open(tester, exercises, title: 'Tuesday');
      expect(find.text('3 exercises on 2 pages'), findsOneWidget);
      expect(shown(tester).first.text, contains('Tuesday'));
      expect(shown(tester).first.boards, hasLength(3));

      await tester.tapAndSettle(find.text('Save as PDF'));
      expect(files, ['Tuesday.pdf']);
      expect(made.single.$1, exercises);
      expect(made.single.$2.header, 'Tuesday');
      expect(find.text('Sheet saved'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('Close'));
      expect(find.text('Save as PDF'), findsNothing);
    });
  }

  testWidgets('Every choice is seen at once, and the next sheet begins with it', (tester) async {
    await start(tester, screen: Screens.desktop);
    await open(tester, exercises, title: 'First');
    await tester.tapAndSettle(find.text('1'));
    expect(find.text('3 exercises on 4 pages'), findsOneWidget);
    await turn(tester, 'Solutions');
    expect(find.text('3 exercises on 3 pages'), findsOneWidget);
    expect(shown(tester).first.lines, isNotEmpty);
    await turn(tester, 'Lines to write on');
    expect(shown(tester).first.lines, isEmpty);
    expect(shown(tester).first.text, isNot(contains('Móricz')));
    await turn(tester, 'Players');
    expect(shown(tester).first.text, contains('Móricz'));
    await turn(tester, 'Seen by the side to move');
    await tester.enterText(find.widgetWithText(TextField, 'Text at the top'), 'Second / two');
    await tester.enterText(find.widgetWithText(TextField, 'Text at the bottom'), 'The club');
    await tester.pumpAndSettle();
    expect(shown(tester).first.text, contains('Second / two'));
    expect(shown(tester).first.text, contains('The club'));
    await tester.ensureVisible(find.text('US Letter'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('US Letter'));
    expect(shown(tester).first.size, Paper.letter.size);

    await tester.tapAndSettle(find.text('Save as PDF'));
    expect(files, ['Second   two.pdf']);

    await start(tester);
    final options = tester.container().read(sheetOptionsProvider);
    expect(options.perPage, 1);
    expect(options.hasSolutions, isFalse);
    expect(options.hasLines, isFalse);
    expect(options.showsPlayers, isTrue);
    expect(options.isSeenFromTurn, isTrue);
    expect(options.footer, 'The club');
    // That was only for the other sheet.
    expect(options.header, '');
    expect(tester.container().read(paperProvider), Paper.letter);
  });

  testWidgets('What makes no difference is not asked', (tester) async {
    await start(tester);
    await open(tester, [entryOf('[FEN "8/8/8/8/8/1k6/8/K7 w - - 0 1"]\n\n*')]);
    expect(find.text('1 exercise on 1 page'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(find.text('Lines to write on'), findsOneWidget);
    expect(find.text('Players'), findsNothing);
    expect(find.text('Solutions'), findsNothing);
  });

  testWidgets(
    'Says when the file could not be saved, and nothing when the user changed their mind',
    (tester) async {
      await start(tester);
      await open(tester, exercises);
      isCancelled = true;
      await tester.tapAndSettle(find.text('Save as PDF'));
      expect(files, ['Chess exercises.pdf']);
      expect(find.byType(SnackBar), findsNothing);

      problem = const FileSystemException('full');
      await tester.tapAndSettle(find.text('Save as PDF'));
      expect(tester.takeException(), isA<FileSystemException>());
      expect(find.text('The file could not be saved.'), findsOneWidget);
    },
  );

  testWidgets('The position on the board becomes an exercise, with what comes next', (
    tester,
  ) async {
    await start(tester);
    await tester.openBoard();
    await tester.show(readGame('1. e4 e5 2. Nf3 Nc6 *').game.toStart().forward());
    await tester.chooseFromMenu('Print this position');
    expect(shown(tester).first.text, contains('Black to move'));
    await tester.tapAndSettle(find.text('Save as PDF'));
    final [(game: exercise, title: _)] = made.single.$1;
    expect(exercise.start.position.turn, Side.black);
    expect(exercise.toEnd().moves.map((move) => move.san), ['e5', 'Nf3', 'Nc6']);
  });

  testWidgets('The puzzles of a set become a sheet, after the move that leads to them', (
    tester,
  ) async {
    await start(tester);
    final puzzles = [shortPuzzle('a'), longPuzzle('b')];
    final now = DateTime(2026, 5);
    final woodpecker = addSet(database, puzzles, name: 'Forks', now: now);
    final spaced = addSpacedSet(database, puzzles, name: 'Pins', now: now, id: newId());
    tester.container()
      ..invalidate(woodpeckerProvider)
      ..invalidate(spacedProvider);
    for (final location in ['woodpecker/$woodpecker', 'spaced/$spaced']) {
      await tester.openAt('/training/$location');
      await tester.chooseFromMenu('Make a sheet with exercises');
      await tester.tapAndSettle(find.text('Save as PDF'));
      await tester.tapAndSettle(find.byTooltip('Close'));
    }
    expect(files, ['Forks.pdf', 'Pins.pdf']);
    for (final (entries, _) in made) {
      for (final (index, (:game, title: _)) in entries.indexed) {
        final exercise = puzzles[index].start();
        expect(game.start.position.turn, exercise.side);
        expect(game.toEnd().moves.map((move) => move.move), exercise.line.skip(1));
      }
    }
  });

  testWidgets('Puzzles from games say who played them', (tester) async {
    await start(tester);
    await tester.addOwnPuzzles(3);
    await tester.openAt('/training/games/own/other');
    await tester.chooseFromMenu('Make a sheet with exercises');
    await tester.tapAndSettle(find.text('Save as PDF'));
    final (entries, _) = made.single;
    expect(entries, hasLength(3));
    expect(entries.first.game.tags, containsPair('White', 'Ada'));
    expect(entries.first.game.start.children.single.san, 'Ra8#');
  });

  testWidgets('The positions of a book become a sheet, but not its games', (tester) async {
    await start(tester);
    final id = await tester.container().read(bookShelfProvider.notifier).add((
      name: 'Tactics.pgn',
      bytes: utf8.encode(bookPgn),
    ));
    await tester.openAt('/books/$id');
    await tester.chooseFromMenu('Make a sheet with exercises');
    await tester.tapAndSettle(find.text('Save as PDF'));
    expect(files, ['Tactics.pdf']);
    final [(:game, title: _)] = made.single.$1;
    expect(game.start.children.single.san, 'Ra8#');
    expect(game.start.words, isEmpty);
    await tester.tapAndSettle(find.byTooltip('Close'));

    await tester.enterText(find.byType(TextField), 'Greco');
    await tester.pumpAndSettle();
    await tester.chooseFromMenu('Make a sheet with exercises');
    expect(find.textContaining('A sheet needs positions to solve.'), findsOneWidget);
    expect(made, hasLength(1));
  });
}
