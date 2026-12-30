// The settings are a list that leads to a page for each part.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/settings/settings_part.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/features/training/training_screen.dart';

import '../support/app.dart';
import '../support/downloads.dart';
import '../support/post_hog.dart';
import '../support/updates.dart';

void main() {
  /// The lines of the list, with what is set.
  Map<String, String> lines(WidgetTester tester) => {
    for (final ListTile(:title, :subtitle, :leading) in tester.widgetList<ListTile>(
      find.byType(ListTile),
    ))
      if (leading is Icon) (title! as Text).data!: (subtitle! as Text).data!,
  };

  testWidgets('each line says what is set, and leads to its page', (tester) async {
    await tester.startApp(
      onBoard: false,
      downloads: FakeDownloads(),
      postHog: FakePostHog(),
      overrides: FakeSite().overrides,
    );
    await tester.openScreen('Settings');
    final all = lines(tester);
    expect(all.keys, [
      'Appearance',
      'Board and pieces',
      'While you play',
      'Sounds and vibration',
      'Engine',
      'Downloads',
      'Backup',
      'Updates',
      'Statistics',
      'About',
    ]);
    expect(all['Appearance'], 'Dark, Blue');
    expect(all['Statistics'], 'On');
    for (final name in all.keys) {
      await tester.ensureVisible(find.text(name));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text(name));
      expect(find.widgetWithText(AppBar, name), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget, reason: name);
    }
  });

  testWidgets('what there is not on a system has no line', (tester) async {
    await tester.startApp(onBoard: false);
    await tester.openScreen('Settings');

    expect(lines(tester).keys, isNot(contains('Statistics')));
    // Its address leads to the list.
    await tester.openAt(SettingsPart.statistics.location);
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
  });

  testWidgets('a line changes with what is set', (tester) async {
    await tester.startApp(onBoard: false, screen: Screens.desktop);
    await tester.openAt(SettingsPart.appearance.location);
    expect(lines(tester)['Appearance'], 'Dark, Blue');
    await tester.tapAndSettle(find.text('Light'));
    expect(lines(tester)['Appearance'], 'Light, Blue');
  });

  testWidgets('with room for both, the page is beside the list', (tester) async {
    await tester.startApp(onBoard: false, screen: Screens.desktop);
    await tester.openScreen('Settings');
    // The first one is open.
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Appearance'), findsOneWidget);
    await tester.tapAndSettle(find.text('Engine'));
    expect(find.widgetWithText(AppBar, 'Engine'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    // What is open stays open in a smaller window, with a way back.
    tester.resizeTo(Screens.phone);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Engine'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Settings'), findsNothing);
    await tester.tapAndSettle(find.byType(BackButton));
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TrainingScreen), findsOneWidget);
  });

  testWidgets('large text needs the room for one of them', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.startApp(onBoard: false, screen: const Size(1000, 700));
    await tester.openScreen('Settings');
    expect(find.byType(AppBar), findsOneWidget);
  });
}
