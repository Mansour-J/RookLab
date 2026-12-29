import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/settings/statistics_section.dart';
import 'package:rooklab/statistics/statistics.dart';

import '../support/app.dart';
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
    await tester.scrollUntilVisible(section, 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(section);
    await tester.pumpAndSettle();
  }

  Consent consentIn(WidgetTester tester) => tester.container().read(statisticsProvider);

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text(text));
  }

  /// The number of somebody who agrees now.
  Future<String> agree(WidgetTester tester) async {
    await tap(tester, title);
    return (consentIn(tester) as Allowed).id;
  }

  String messageIn(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField).first).controller!.text;

  testWidgets('can be allowed and stopped at any time', (tester) async {
    await open(tester);
    bool isOn() =>
        tester.widget<Switch>(find.descendant(of: section, matching: find.byType(Switch))).value;
    expect(isOn(), isFalse);
    expect(find.text('Have it deleted'), findsNothing);

    final id = await agree(tester);
    expect(isOn(), isTrue);
    await tester.pump(const Duration(seconds: 10));
    expect(postHog.told, [
      'app:statistics_allow {asked_after: settings, progress: nothing, days_of_use: 0}',
      'app:visit_start',
    ]);

    await tap(tester, title);
    expect(isOn(), isFalse);
    expect(consentIn(tester), isA<Refused>());
    expect(find.textContaining(id), findsNothing);
    expect(savedTexts['statistics.json'], isNot(contains(id)));
    await tester.pump(const Duration(days: 1));
    expect(postHog.requests, hasLength(1));
  });

  testWidgets('leads to everything that is counted', (tester) async {
    await open(tester);
    await tap(tester, 'Everything that is counted');
    expect('${site.opened.single}', 'https://rooklab.mansour.co.nz/privacy.html#statistics');
  });

  testWidgets('has a message ready for whoever wants it deleted', (tester) async {
    await open(tester);
    final id = await agree(tester);
    final request = 'Please delete what was counted under the number $id.';
    await tap(tester, 'Have it deleted');
    expect(messageIn(tester), request);
    expect(web.sent, isEmpty, reason: 'the user sends it');
    await tester.tapAndSettle(find.text('Send'));
    expect(web.sent.single['message'], request);
    // They can go on, or stop it now.
    expect(consentIn(tester), isA<Allowed>());
  });

  testWidgets('keeps what the user has written and not sent yet', (tester) async {
    await open(tester);
    final id = await agree(tester);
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
