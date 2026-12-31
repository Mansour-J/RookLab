import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/day_grid.dart';

void main() {
  Future<void> show(WidgetTester tester, {required double width}) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: DayGrid(
              // A Thursday.
              today: DateTime(2026, 12, 31),
              counts: {
                DateTime(2026, 12, 31): 5,
                DateTime(2026, 12, 21): 50,
                DateTime(2026, 12, 20): 0,
                DateTime(2025, 12, 22): 9,
              },
              describe: (day, count) => '${day.day}.${day.month}.: $count',
              summary: (days, weeks) => '$days days in $weeks weeks',
              startLabel: (day) => 'From ${day.day}.${day.month}.',
              less: 'Less',
              more: 'More',
            ),
          ),
        ),
      ),
    ),
  );

  /// What the days with something on them say, from the first to the last.
  List<String?> days(WidgetTester tester) => [
    for (final tooltip in tester.widgetList<Tooltip>(find.byType(Tooltip))) tooltip.message,
  ];

  Offset placeOf(WidgetTester tester, String message) =>
      tester.getCenter(find.byWidgetPredicate((it) => it is Tooltip && it.message == message));

  testWidgets('shows as many weeks as there is room for, the last one with today', (tester) async {
    await show(tester, width: 99);
    // Six columns of 14 with gaps of 3 between them: from the 23rd of November on.
    expect(find.bySemanticsLabel('2 days in 6 weeks'), findsOneWidget);
    expect(find.text('From 23.11.'), findsOneWidget);
    expect(days(tester), ['21.12.: 50', '31.12.: 5']);
    // A week and three days later.
    expect(placeOf(tester, '31.12.: 5') - placeOf(tester, '21.12.: 50'), const Offset(17, 3 * 17));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a year at most', (tester) async {
    tester.view
      ..physicalSize = const Size(2000, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await show(tester, width: 1900);
    expect(find.bySemanticsLabel('2 days in 53 weeks'), findsOneWidget);
    expect(find.text('From 29.12.'), findsOneWidget);
  });
}
