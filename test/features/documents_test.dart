import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fake_book.dart';

void main() {
  /// The titles on the shelf, from the top.
  List<String> titles(WidgetTester tester) => [
    for (final tile in tester.widgetList<Text>(find.byType(Text)))
      if (tile.data case final text? when text.startsWith('Book ')) text,
  ];

  Future<FakeLibrary> startWith(
    WidgetTester tester,
    Map<String, FakeBook> books, {
    Size screen = Screens.phone,
  }) async {
    final library = FakeLibrary(books);
    await tester.startApp(onBoard: false, screen: screen, overrides: library.overrides);
    await tester.openScreen('Books');
    return library;
  }

  group('the shelf', () {
    testWidgets('has books with pages, the last one read at the top', (tester) async {
      final library = await startWith(tester, {
        for (final name in ['a', 'b', 'c']) '$name.pdf': FakeBook(title: 'Book $name'),
      });
      await tester.tapAndSettle(find.text('Add a book'));
      expect(titles(tester), ['Book c', 'Book b', 'Book a']);
      expect(find.text('PDF · 12 pages'), findsNWidgets(3));

      await tester.tapAndSettle(find.text('Book a'));
      expect(find.text('Page 1 of 12'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      await tester.pump(const Duration(seconds: 1));
      await tester.tapAndSettle(find.byTooltip('Back to the books'));
      expect(titles(tester).first, 'Book a');
      expect(find.textContaining('PDF · Page'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('More: Book b'));
      await tester.tapAndSettle(find.text('Keep at the top'));
      expect(titles(tester).first, 'Book b');
      expect(library.files.files, hasLength(3));
    });
  });
}
