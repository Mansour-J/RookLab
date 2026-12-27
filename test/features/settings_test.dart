import 'dart:io';

import 'package:chessground/chessground.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_colors.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';
import '../support/updates.dart';

final _themeKey = PreferenceKey.themeMode.storageKey;

ThemeMode _selectedTheme(WidgetTester tester) => tester
    .widget<SegmentedButton<ThemeMode>>(find.byType(SegmentedButton<ThemeMode>))
    .selected
    .single;

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(NavigationBar))).brightness;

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

      await tester.openScreen('Settings');
      expect(_selectedTheme(tester), ThemeMode.system);
    });

    testWidgets('can be chosen, and is still set after a restart', (tester) async {
      await tester.startApp();
      await tester.openScreen('Settings');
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
        await tester.openScreen('Settings');
        expect(_selectedTheme(tester), mode, reason: 'after a restart');
      }
    });

    for (final damaged in ['sepia', 7]) {
      testWidgets('follows the system when "$damaged" is stored', (tester) async {
        storePreferences({_themeKey: damaged});
        await tester.startApp();
        await tester.openScreen('Settings');
        expect(_selectedTheme(tester), ThemeMode.system);
      });
    }
  });

  group('the board', () {
    ChessboardSettings settings(WidgetTester tester) =>
        tester.widget<Chessboard>(find.byType(Chessboard)).settings;

    void expectAll(
      WidgetTester tester, {
      required BoardColors colors,
      required PieceDesign pieces,
      required bool hasCoordinates,
      required MoveSpeed speed,
    }) {
      final actual = settings(tester);
      expect(actual.colorScheme, colors.scheme);
      expect(actual.pieceAssets, pieces.assets);
      expect(actual.enableCoordinates, hasCoordinates);
      expect(actual.animationDuration, speed.duration);
    }

    testWidgets('looks the way it was chosen, at once and after a restart', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Settings');
      // The preview.
      expectAll(
        tester,
        colors: BoardColors.petrol,
        pieces: PieceDesign.merida,
        hasCoordinates: true,
        speed: MoveSpeed.normal,
      );

      await tester.tapAndSettle(find.byTooltip('Walnut'));
      expect(find.textContaining('Walnut'), findsOneWidget);
      await tester.tap(find.byTooltip('Celtic'));
      await tester.runAsync(PieceDesign.celtic.load);
      await tester.pumpAndSettle();
      expect(find.textContaining('Celtic'), findsOneWidget);
      await tester.tapAndSettle(find.text('Coordinates'));
      await tester.tapAndSettle(find.text('Slow'));

      void expectChosen() => expectAll(
        tester,
        colors: BoardColors.walnut,
        pieces: PieceDesign.celtic,
        hasCoordinates: false,
        speed: MoveSpeed.slow,
      );
      expectChosen();
      await tester.openBoard();
      expectChosen();

      await tester.startApp(screen: Screens.tablet);
      expectChosen();
      expect(ChessgroundImages.instance.isAllLoaded(PieceDesign.celtic.assets), isTrue);
    });

    testWidgets('shows the speed by playing a move', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Settings');
      final positions = {tester.piecesOnBoard};
      for (var i = 0; i < 6; i++) {
        for (final speed in ['Slow', 'Instant', 'Fast', 'Normal']) {
          await tester.tapAndSettle(find.text(speed));
          positions.add(tester.piecesOnBoard);
        }
      }
      // It starts over at the end of its game.
      expect(positions, hasLength(17));
    });

    testWidgets('has a default for everything that is damaged', (tester) async {
      storePreferences({
        PreferenceKey.boardColors.storageKey: 'rainbow',
        PreferenceKey.pieceDesign.storageKey: 7,
        PreferenceKey.coordinates.storageKey: true,
        PreferenceKey.moveSpeed.storageKey: '',
      });
      await tester.startApp();
      expectAll(
        tester,
        colors: BoardColors.petrol,
        pieces: PieceDesign.merida,
        hasCoordinates: true,
        speed: MoveSpeed.normal,
      );
    });

    testWidgets('tells screen readers what can be chosen', (tester) async {
      final semantics = tester.ensureSemantics();
      storePreferences({PreferenceKey.boardColors.storageKey: 'plum'});
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Settings');
      for (final (label, isSelected) in [
        ('Plum', true),
        ('Grey', false),
        ('Merida', true),
        ('Celtic', false),
      ]) {
        expect(
          tester.getSemantics(find.byTooltip(label)),
          isSemantics(
            tooltip: label,
            isButton: true,
            isSelected: isSelected,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
          ),
        );
      }
      semantics.dispose();
    });
  });

  testWidgets('leads to the privacy policy', (tester) async {
    final site = FakeSite();
    await tester.startApp(overrides: site.overrides);
    await tester.openScreen('Settings');
    final entry = find.text('Privacy policy');
    await tester.scrollUntilVisible(entry, 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(entry);
    expect('${site.opened.single}', 'https://rooklab.mansour.co.nz/privacy.html');
    // It has to stay where Google Play looks for it.
    expect(File('site/privacy.html').existsSync(), isTrue);
  });

  // What the page lists is only known in a real build, so the integration test checks that.
  testWidgets('the licence page opens, in the same spelling', (tester) async {
    await tester.startApp();
    await tester.openScreen('Settings');
    await tester.openLicences();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Licences'), findsOneWidget);
  });
}
