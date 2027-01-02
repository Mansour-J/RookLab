import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/books/diagram_traits.dart';
import 'package:rooklab/features/sheet/sheet_screen.dart';
import 'package:rooklab/sheets/solution_text.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/studies/keep_studies.dart';

import '../support/app.dart';
import '../support/fake_book.dart';

const _ruyLopez = 'r1bqkbnr/pppp1ppp/2n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3';
const _opposition = '8/8/4k3/8/4PK2/8/8/8 w - - 0 1';
const _rooks = '1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1';
const _noKing = '8/8/4k3/8/4P3/8/8/8 w - - 0 1';

/// Two books: one about openings, and one about endings with a diagram that was not read well.
Future<FakeLibrary> _start(
  WidgetTester tester, {
  Size screen = Screens.phone,
  List<Override> overrides = const [],
}) async {
  final library = FakeLibrary({
    'endings.pdf': FakeBook(
      boards: {
        2: [
          printedBoard(_opposition, area: const Rect.fromLTWH(0.3, 0.1, 0.4, 0.27)),
          printedBoard(_rooks, area: const Rect.fromLTWH(0.3, 0.6, 0.4, 0.27), bottom: Side.black),
        ],
        5: [printedBoard(_noKing, certainty: 0.2)],
      },
    ),
    'openings.pdf': FakeBook(
      title: 'Openings in plain words',
      boards: {
        1: [printedBoard(_ruyLopez)],
      },
    ),
  });
  await tester.startApp(
    onBoard: false,
    screen: screen,
    overrides: [...library.overrides, ...overrides],
  );
  await tester.openScreen('Books');
  await tester.tapAndSettle(find.text('Add a book'));
  for (final name in ['Endings for everyone', 'Openings in plain words']) {
    await tester.tapAndSettle(find.text(name));
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAndSettle(find.byTooltip('Back to the books'));
  }
  return library;
}

Finder tile(int index) =>
    find.ancestor(of: find.byType(MiniBoard).at(index), matching: find.byType(InkWell)).first;

extension on WidgetTester {
  List<String> get boards => [
    for (final board in widgetList<MiniBoard>(find.byType(MiniBoard)))
      if (board.size != 112) board.fen,
  ];

  Future<void> choose(String label) async {
    await ensureVisible(find.text(label).last);
    await pumpAndSettle();
    await tapAndSettle(find.text(label).last);
  }

  /// Opens the filter, chooses this there, and looks at what is left.
  Future<List<String>> filter(List<String> labels) async {
    await tapAndSettle(find.byIcon(Icons.tune));
    for (final label in labels) {
      await choose(label);
    }
    await tapAndSettle(find.byWidgetPredicate((it) => it is FilledButton));
    return boards;
  }
}

void main() {
  testWidgets('a page without diagrams says how they get there', (tester) async {
    final library = FakeLibrary({'a.pdf': FakeBook()});
    await tester.startApp(onBoard: false, overrides: library.overrides);
    await tester.openScreen('Books');
    expect(find.text('Search diagrams'), findsNothing);
    await tester.tapAndSettle(find.text('Add a book'));
    await tester.tapAndSettle(find.byTooltip('Back to the books'));
    await tester.tapAndSettle(find.text('Search diagrams'));
    expect(find.textContaining('finds the diagrams of a book while you read it'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to the books'));
    expect(find.text('Endings for everyone'), findsOneWidget);
  });

  testWidgets('finds diagrams by words, and opens the book there', (tester) async {
    await _start(tester);
    await tester.tapAndSettle(find.text('Search diagrams'));
    expect(find.text('4 diagrams'), findsOneWidget);
    final field = find.byType(TextField);
    await tester.enterText(field, 'ruy lop');
    await tester.pumpAndSettle();
    expect(tester.boards, [_ruyLopez.replaceFirst('3 3', '0 1')]);
    expect(find.textContaining('Ruy Lopez'), findsOneWidget);
    await tester.enterText(field, 'endings');
    await tester.pumpAndSettle();
    expect(find.text('3 diagrams'), findsOneWidget);
    await tester.enterText(field, 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('No diagram in your books is like that.'), findsOneWidget);

    await tester.enterText(field, 'endings');
    await tester.pumpAndSettle();
    await tester.tapAndSettle(tile(1));
    expect(find.text('Page 2, diagram 2'), findsOneWidget);
    expect(tester.container().read(boardControllerProvider).game.position.fen, _rooks);

    // A note that is written there can be found at once.
    await tester.tapAndSettle(find.text('Add a note'));
    await tester.enterText(find.byType(EditableText).last, 'Build a bridge');
    await tester.tapAndSettle(find.text('Close'));
    await tester.tapAndSettle(find.byTooltip('Close'));
    await tester.tapAndSettle(find.byTooltip('Back to the books'));
    expect(find.text('3 diagrams'), findsOneWidget);
    await tester.enterText(field, 'bridge');
    await tester.pumpAndSettle();
    expect(tester.boards, [_rooks]);
    expect(find.text('Build a bridge'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('finds diagrams by what is on them', (tester) async {
    await _start(tester);
    await tester.tapAndSettle(find.text('Search diagrams'));
    expect(await tester.filter(['Endgame', 'Rook ending']), [_rooks]);
    expect(find.byType(InputChip), findsNWidgets(2));
    await tester.tapAndSettle(find.byTooltip('Remove this filter').last);
    expect(tester.boards, hasLength(3));
    expect(await tester.filter(['Show all', 'Middlegame']), isEmpty);
    expect(await tester.filter(['Middlegame', 'Not read for certain']), [_noKing]);
    await tester.filter(['Show all', 'With a note']);
    expect(find.text('No diagram'), findsOneWidget);
  });

  testWidgets('finds diagrams by what is special about them', (tester) async {
    const doubled = '8/5k2/4p3/4p3/8/2B1K3/4P3/8';
    const opposite = 'r4rk1/ppp2ppp/2nq1n2/3p4/3P2b1/2NBPN2/PPQ2PPP/2KR3R';
    await _start(tester);
    for (final (number, fen) in [(1, doubled), (2, opposite)]) {
      database.execute('UPDATE diagrams SET fen = ? WHERE page = 2 AND number = ?', [
        '$fen w - - 0 1',
        number,
      ]);
    }
    await tester.tapAndSettle(find.text('Search diagrams'));
    expect(await tester.filter(['Doubled pawn']), [startsWith(doubled)]);
    expect(await tester.filter(['Show all', 'Castled on opposite sides']), [startsWith(opposite)]);
    // The book opens at that page.
    await tester.tapAndSettle(tile(0));
    expect(find.text('Page 2, diagram 2'), findsOneWidget);
    expect(find.text('Page 2 of 12'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('finds diagrams of one book and of one opening', (tester) async {
    await _start(tester, screen: Screens.desktop);
    await tester.tapAndSettle(find.text('Search diagrams'));
    await tester.tapAndSettle(find.byIcon(Icons.tune));
    await tester.choose('All books');
    await tester.choose('Openings in plain words');
    expect(find.text('Show 1 diagram'), findsOneWidget);
    await tester.tapAndSettle(find.text('Show all'));
    await tester.choose('Any opening');
    await tester.choose('Ruy Lopez');
    await tester.tapAndSettle(find.text('Show 1 diagram'));
    expect(tester.boards.single, startsWith('r1bqkbnr'));

    // From a book, only its own are there at first.
    await tester.tapAndSettle(find.byTooltip('Back to the books'));
    await tester.tapAndSettle(find.text('Endings for everyone'));
    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.text('Diagrams in this book'));
    expect(find.text('3 diagrams'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Endings for everyone'), findsOneWidget);
  });

  testWidgets('finds diagrams by their pieces', (tester) async {
    await _start(tester, screen: Screens.desktop);
    await tester.openBoard();
    tester.container().read(boardControllerProvider.notifier).load(readGame(_rooks).game);
    await tester.openScreen('Books');
    await tester.tapAndSettle(find.text('Search diagrams'));
    await tester.tapAndSettle(find.byIcon(Icons.tune));
    await tester.tapAndSettle(find.text('Set up the pieces'));
    final search = find.widgetWithText(FilledButton, 'Search diagrams');
    expect(tester.widget<FilledButton>(search).onPressed, isNull);
    await tester.tapAndSettle(find.text('As on the board'));
    await tester.tapAndSettle(search);
    await tester.choose('Exactly this position');
    expect(find.text('Show 1 diagram'), findsOneWidget);

    await tester.tapAndSettle(find.text('Change the pieces'));
    await tester.tapAndSettle(find.text('Empty board'));
    await tester.tapAndSettle(find.bySemanticsLabel('White pawn'));
    // On a8.
    final board = tester.getRect(find.byKey(const ValueKey('setup')));
    await tester.tapAt(board.topLeft + const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(search);
    expect(find.text('No diagram is like that'), findsOneWidget);
    await tester.choose('These pieces on these squares');
    expect(find.text('No diagram is like that'), findsOneWidget);
    await tester.choose('These pieces anywhere');
    await tester.tapAndSettle(find.text('Show 4 diagrams'));
    expect(find.widgetWithText(InputChip, 'These pieces anywhere'), findsOneWidget);
  });

  group('the chosen diagrams', () {
    testWidgets('become studies with their notes and moves', (tester) async {
      final kept = <List<NewStudy>>[];
      await _start(
        tester,
        overrides: [
          keepStudiesProvider.overrideWithValue((studies) async {
            kept.add(studies);
            return kept.length > 1;
          }),
        ],
      );
      database.execute("UPDATE diagrams SET note = 'Wait.' WHERE page = 2 AND number = 1");
      await tester.tapAndSettle(find.text('Search diagrams'));
      await tester.tapAndSettle(find.text('Choose diagrams'));
      expect(find.text('0 selected'), findsOneWidget);
      await tester.tapAndSettle(find.text('Select all'));
      expect(find.text('4 selected'), findsOneWidget);
      await tester.tapAndSettle(tile(0));
      expect(find.text('3 selected'), findsOneWidget);
      // The user changes their mind the first time.
      await tester.tapAndSettle(find.text('Keep as studies'));
      expect(find.text('3 selected'), findsOneWidget);
      await tester.tapAndSettle(find.text('Keep as studies'));
      expect(
        find.text('2 studies kept. 1 position is not possible in chess, and was left out.'),
        findsOneWidget,
      );
      expect(find.text('3 selected'), findsNothing);
      final [first, second] = kept.last;
      expect(first.name, 'Endings for everyone, page 2');
      expect(first.game.start.comments, ['Wait.']);
      expect(second.side, Side.black);
      expect(second.game.position.fen, _rooks);
    });

    testWidgets('become a file, or a sheet with exercises', (tester) async {
      final files = <String, String>{};
      await _start(
        tester,
        overrides: [
          saveFileProvider.overrideWithValue((name, bytes) async {
            if (files.isNotEmpty) throw const FormatException('Full');
            files[name] = utf8.decode(bytes);
            return true;
          }),
        ],
      );
      database.execute("UPDATE diagrams SET note = 'Wait.' WHERE page = 2 AND number = 1");
      await tester.tapAndSettle(find.text('Search diagrams'));
      await tester.longPress(tile(1));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Save as a file'));
      expect(files.keys.single, 'Diagrams.pgn');
      expect(files.values.single, contains('[FEN "$_opposition"]'));
      expect(files.values.single, contains('{ Wait. }'));
      await tester.tapAndSettle(find.text('Save as a file'));
      expect(find.text('The file could not be saved.'), findsOneWidget);
      // The message is in front of the buttons.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      Future<SheetScreen> print() async {
        await tester.tapAndSettle(find.text('Make a sheet with exercises'));
        final sheet = tester.widget<SheetScreen>(find.byType(SheetScreen));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        return sheet;
      }

      final one = await print();
      expect(one.title, 'Endings for everyone');
      expect(one.entries.single.title, isNull);
      // Where the solutions are, at the end of the sheet.
      expect(solutionOf(one.entries.single.game.start).map((it) => it.text), contains('Wait.'));
      await tester.tapAndSettle(tile(0));
      final two = await print();
      expect(two.title, isNull);
      expect(two.entries.first.title, 'Openings in plain words, page 1');

      // The first step back ends the choice, and the second one leads to the shelf.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Choose diagrams'), findsOneWidget);
      await tester.tapAndSettle(find.text('Choose diagrams'));
      await tester.tapAndSettle(find.byTooltip('Cancel'));
      expect(find.text('Choose diagrams'), findsOneWidget);
    });
  });

  group('a position', () {
    Diagram diagram(String fen) => Diagram((
      place: (document: '', page: 1, number: 1),
      corners: '0 0 1 0 1 1 0 1',
      fen: fen,
      certainty: 1,
      isCorrected: false,
      note: null,
    ));
    void has(String fen, DiagramPhase phase, Set<DiagramTheme> themes) {
      final traits = traitsOf(diagram(fen));
      expect(traits.themes, themes, reason: fen);
      expect(traits.phase, phase, reason: fen);
    }

    test('is in a phase of the game, and has themes', () {
      has(_ruyLopez, DiagramPhase.opening, {});
      has(
        'r4rk1/ppp2ppp/2nq1n2/3p4/3P2b1/2NBPN2/PPQ2PPP/2KR3R w - - 0 1',
        DiagramPhase.middlegame,
        {DiagramTheme.castledOpposite},
      );
      has('2kr3r/pp3ppp/2n1b3/q7/8/P1N1BP2/1PP3PP/R2Q1RK1 b - - 0 1', DiagramPhase.middlegame, {
        DiagramTheme.castledOpposite,
        DiagramTheme.openFile,
        DiagramTheme.oppositeBishops,
      });
      has(_opposition, DiagramPhase.ending, {
        DiagramTheme.pawnEnding,
        DiagramTheme.isolatedPawn,
        DiagramTheme.passedPawn,
      });
      has(
        '8/5k2/4p3/4p3/8/2B1K3/4P3/8 w - - 0 1',
        DiagramPhase.ending,
        {
          DiagramTheme.minorEnding,
          DiagramTheme.doubledPawn,
          DiagramTheme.isolatedPawn,
          DiagramTheme.passedPawn,
        }..remove(DiagramTheme.passedPawn),
      );
      has('4k3/8/8/8/8/8/8/Q3K2q w - - 0 1', DiagramPhase.ending, {DiagramTheme.queenEnding});
      has('4k3/2r2ppp/8/8/8/1B3N2/5PPP/4K3 w - - 0 1', DiagramPhase.ending, {
        DiagramTheme.openFile,
        DiagramTheme.unequalPieces,
      });
      has('4k1n1/5ppp/8/8/8/1B3B2/5PPP/4K3 w - - 0 1', DiagramPhase.ending, {
        DiagramTheme.minorEnding,
        DiagramTheme.unequalPieces,
      });
      has('4k3/8/8/8/8/8/8/4K3 w - - 0 1', DiagramPhase.ending, {});
      has(_noKing, DiagramPhase.ending, {DiagramTheme.pawnEnding});
    });
  });
}
