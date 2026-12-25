import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';

final _themeKey = PreferenceKey.themeMode.storageKey;

ThemeMode _selectedTheme(WidgetTester tester) => tester
    .widget<SegmentedButton<ThemeMode>>(find.byType(SegmentedButton<ThemeMode>))
    .selected
    .single;

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(NavigationBar))).brightness;

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
}

void main() {
  group('the theme', () {
    testWidgets('follows the system until one is chosen', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.startApp();
      expect(_brightness(tester), Brightness.dark);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(_brightness(tester), Brightness.light);

      await _openSettings(tester);
      expect(_selectedTheme(tester), ThemeMode.system);
    });

    testWidgets('can be chosen, and is still set after a restart', (tester) async {
      await tester.startApp();
      await _openSettings(tester);
      for (final (label, mode, brightness) in [
        ('Dark', ThemeMode.dark, Brightness.dark),
        ('Light', ThemeMode.light, Brightness.light),
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(_selectedTheme(tester), mode);
        expect(_brightness(tester), brightness);

        await tester.startApp();
        expect(_brightness(tester), brightness, reason: 'after a restart');
        await _openSettings(tester);
        expect(_selectedTheme(tester), mode, reason: 'after a restart');
      }
    });

    for (final damaged in ['sepia', 7]) {
      testWidgets('follows the system when "$damaged" is stored', (tester) async {
        storePreferences({_themeKey: damaged});
        await tester.startApp();
        await _openSettings(tester);
        expect(_selectedTheme(tester), ThemeMode.system);
      });
    }
  });

  // What the page lists is only known in a real build, so the integration test checks that.
  testWidgets('the licence page opens, in the same spelling', (tester) async {
    await tester.startApp();
    await _openSettings(tester);
    await tester.tap(find.text('Open-source licences'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Licences'), findsOneWidget);
  });
}
