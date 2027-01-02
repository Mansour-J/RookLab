import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/text_document.dart';
import 'package:rooklab/features/books/diagrams_screen.dart';
import 'package:rooklab/features/books/document_tile.dart';

import 'app.dart';
import 'every_screen.dart';
import 'fake_book.dart';

const _ending = '1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1';
const _opening = 'r1bqkbnr/pppp1ppp/2n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R';

Words _say(String text, {String? link}) =>
    (text: text, isBold: false, isItalic: false, isRaised: false, link: link, picture: null);

/// Visits every page about books as files, in every state that they can have.
Future<void> onDocuments(
  WidgetTester tester,
  Size screen,
  Future<void> Function(String name) check,
) async {
  const printed = 'endings.pdf', flowing = 'openings.epub', broken = 'broken.pdf';
  const upper = Rect.fromLTWH(0.3, 0.1, 0.4, 0.27), lower = Rect.fromLTWH(0.3, 0.6, 0.4, 0.27);
  final library = FakeLibrary({
    broken: FakeBook(title: 'A file that did not arrive in one piece'),
    flowing: FakeTextBook(
      [
        [
          Paragraph([_say('The Ruy Lopez')], heading: 1),
          Paragraph([
            _say('White looks at the knight, and at '),
            _say('the next page', link: 'next'),
          ]),
          const BoardBlock(_opening),
          const RuleBlock(),
        ],
        [
          Paragraph([_say('The end')]),
        ],
      ],
      title: 'Openings in plain words, for those who want to understand them',
      links: const {'next': 2},
      chapters: const [(title: 'The Ruy Lopez', page: 1, depth: 0)],
    ),
    printed: FakeBook(
      chapters: const [
        (title: 'Endings with rooks and a pawn that is about to promote', page: 1, depth: 0),
        (title: 'The bridge', page: 2, depth: 1),
      ],
      boards: {
        1: [
          printedBoard(_ending, area: upper),
          printedBoard(_ending, area: lower, bottom: Side.black, certainty: 0.2),
        ],
      },
    ),
  })..problems[broken] = DocumentProblem.damaged;
  await tester.startApp(screen: screen, onBoard: false, overrides: library.overrides);
  Future<void> open(String name) async {
    await tester.openAt(documentLocation(FakeLibrary.idOf(name)));
    // What was read last is saved a moment later.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  await tester.openAt(diagramsLocation());
  await check('books, no diagrams');
  await tester.openScreen('Books');
  // A low window with large text has to scroll.
  await tester.ensureVisible(find.text('Add a book'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Add a book'));
  await check('books, files');

  await open(broken);
  await check('document, damaged');
  await open(flowing);
  await check('document, text');
  await open(printed);
  await check('document');
  await tester.chooseFromMenu('Contents');
  await check('document, contents');
  await tester.tapAndSettle(find.text('The bridge'));
  await tester.tapAndSettle(find.textContaining(' of 12'));
  await showKeyboardOn(tester);
  await check('document, go to a page');
  await hideKeyboardOn(tester);
  await tester.tapAndSettle(find.text('Cancel'));
  await tester.tapAndSettle(find.byTooltip('More'));
  await check('document, menu');
  // With large text, these menus cover what comes next.
  await tester.tapAndSettle(find.byTooltip('More'));

  final id = FakeLibrary.idOf(printed);
  await tester.openAt(documentLocation(id, page: 1, diagram: 2));
  await check('document, diagram');
  await tester.tapAndSettle(find.byTooltip(RegExp('^More: Page')));
  await check('document, menu of a diagram');
  await tester.tapAndSettle(find.byTooltip(RegExp('^More: Page')));
  await tester.openAt(documentLocation(id, page: 1, diagram: 1));
  await tester.tapAndSettle(find.text('Add a note'));
  await tester.enterText(find.byType(EditableText).last, 'The rook builds a bridge. ' * 4);
  await showKeyboardOn(tester);
  await check('document, note');
  await hideKeyboardOn(tester);
  await tester.tapAndSettle(find.text('Close'));
  await check('document, diagram with a note');

  await tester.openAt(diagramsLocation());
  await check('diagrams');
  await tester.tapAndSettle(find.byIcon(Icons.tune));
  await check('diagrams, filter');
  await tester.ensureVisible(find.text('Set up the pieces'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Set up the pieces'));
  await check('diagrams, pieces');
  await tester.tapAndSettle(find.text('As on the board'));
  await tester.ensureVisible(find.widgetWithText(FilledButton, 'Search diagrams'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Search diagrams'));
  await check('diagrams, filter with pieces');
  await tester.tapAndSettle(find.byType(FilledButton).hitTestable().last);
  await check('diagrams, nothing found');
  await tester.tapAndSettle(find.byTooltip('Remove this filter'));
  await tester.tapAndSettle(find.text('Choose diagrams'));
  await tester.tapAndSettle(find.text('Select all'));
  await check('diagrams, selected');
  await tester.pump(const Duration(seconds: 1));
}
