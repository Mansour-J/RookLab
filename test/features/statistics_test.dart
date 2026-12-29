import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/settings/statistics_section.dart';
import 'package:rooklab/statistics/statistics.dart';

import '../support/app.dart';
import '../support/every_screen.dart';
import '../support/post_hog.dart';
import '../support/updates.dart';

void main() {
  const title = 'Count what I use';
  final section = find.byType(StatisticsSection);
  late FakePostHog postHog;
  late FakeSite site;

  Future<void> open(WidgetTester tester) async {
    postHog = FakePostHog();
    site = FakeSite();
    await tester.startApp(onBoard: false, postHog: postHog, overrides: site.overrides);
    await tester.openScreen('Settings');
    await tester.scrollToSection(StatisticsSection);
  }

  /// The number of the device.
  String? idIn(WidgetTester tester) => tester.container().read(statisticsProvider);

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text(text));
  }

  String messageIn(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField).first).controller!.text;

  testWidgets('can be switched off and on at any time', (tester) async {
    await open(tester);
    bool isOn() =>
        tester.widget<Switch>(find.descendant(of: section, matching: find.byType(Switch))).value;
    expect(isOn(), isTrue);
    final id = idIn(tester)!;
    expect(find.textContaining(id), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(postHog.told, ['app:visit_start {days_of_use: 0}']);
    postHog.clear();

    await tap(tester, title);
    expect(isOn(), isFalse);
    expect(idIn(tester), isNull);
    expect(find.text('Have it deleted'), findsNothing);
    await tester.pump(const Duration(days: 1));
    expect(postHog.requests, isEmpty);

    await tap(tester, title);
    expect(isOn(), isTrue);
    expect(find.textContaining(idIn(tester)!), findsOneWidget);
    expect(find.textContaining(id), findsNothing);
    await tester.pump(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 10));
    expect(postHog.told, ['app:visit_start {days_of_use: 0}', 'app:visit_continue {minutes: 1}']);
  });

  testWidgets('leads to everything that is counted', (tester) async {
    await open(tester);
    await tap(tester, 'Everything that is counted');
    expect('${site.opened.single}', 'https://rooklab.mansour.co.nz/privacy.html#statistics');
  });

  testWidgets('has a message ready for whoever wants it deleted', (tester) async {
    await open(tester);
    final id = idIn(tester);
    final request = 'Please delete what was counted under the number $id.';
    await tap(tester, 'Have it deleted');
    expect(messageIn(tester), request);
    expect(web.sent, isEmpty, reason: 'the user sends it');
    await tester.tapAndSettle(find.text('Send'));
    expect(web.sent.single['message'], request);
    // They can go on, or switch it off now.
    expect(idIn(tester), id);
  });

  testWidgets('keeps what the user has written and not sent yet', (tester) async {
    await open(tester);
    final id = idIn(tester);
    await tester.openFeedback();
    await tester.enterText(find.byType(TextField).first, 'The board is nice.');
    await tester.tapAndSettle(find.text('Cancel'));
    for (var i = 0; i < 2; i++) {
      await tap(tester, 'Have it deleted');
      expect(
        messageIn(tester),
        'The board is nice.\n\nPlease delete what was counted under the number $id.',
      );
      await tester.tapAndSettle(find.text('Cancel'));
    }
  });

  testWidgets('is not there if there is nowhere to send anything', (tester) async {
    await tester.startApp(onBoard: false);
    await tester.openScreen('Settings');
    await tester.scrollUntilVisible(
      find.text('Privacy policy'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(section, findsNothing);
    expect(find.text(title), findsNothing);
  });
}
