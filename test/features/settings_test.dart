import 'dart:io';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' show Square;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_background.dart';
import 'package:rooklab/chessboard/board_design.dart';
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
      required BoardDesign colors,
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
        colors: BoardDesign.petrol,
        pieces: PieceDesign.merida,
        hasCoordinates: true,
        speed: MoveSpeed.normal,
      );

      await tester.tapAndSettle(find.text('Board').last);
      await tester.tapAndSettle(find.byTooltip('Walnut'));
      expect(find.text('Walnut · Merida'), findsOneWidget);
      await tester.tapAndSettle(find.text('Pieces'));
      await tester.scrollUntilVisible(
        find.byTooltip('Celtic'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Celtic'));
      await tester.runAsync(PieceDesign.celtic.load);
      await tester.pumpAndSettle();
      expect(find.text('Walnut · Celtic'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.text('Walnut'), findsOneWidget);
      expect(find.text('Celtic'), findsOneWidget);
      await tester.tapAndSettle(find.text('Coordinates'));
      await tester.tapAndSettle(find.text('Slow'));

      void expectChosen() => expectAll(
        tester,
        colors: BoardDesign.walnut,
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
        PreferenceKey.boardColors.storageKey: 'gone',
        PreferenceKey.pieceDesign.storageKey: 7,
        PreferenceKey.coordinates.storageKey: true,
        PreferenceKey.moveSpeed.storageKey: '',
      });
      await tester.startApp();
      expectAll(
        tester,
        colors: BoardDesign.petrol,
        pieces: PieceDesign.merida,
        hasCoordinates: true,
        speed: MoveSpeed.normal,
      );
    });

    testWidgets('tells screen readers what can be chosen', (tester) async {
      final semantics = tester.ensureSemantics();
      storePreferences({PreferenceKey.boardColors.storageKey: 'plum'});
      await tester.startApp(screen: Screens.tablet);
      await tester.openAt('/settings/board');
      for (final (label, isSelected) in [('Plum', true), ('Grey', false)]) {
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

    testWidgets('can have a border, which then has the coordinates', (tester) async {
      await tester.startApp();
      final width = tester.getSize(find.byType(Chessboard)).width;
      expect(find.byType(BoardRim), findsNothing);
      await tester.openAt('/settings');
      final border = find.text('Border around the board');
      await tester.scrollUntilVisible(border, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(border);
      await tester.openBoard();
      expect(tester.getSize(find.byType(Chessboard)).width, lessThan(width));
      expect(tester.widget<BoardRim>(find.byType(BoardRim)).coordinates, isTrue);
      expect(settings(tester).enableCoordinates, isFalse);
      // The pieces are still where they are touched.
      for (final square in [Square.e2, Square.e4]) {
        await tester.tapAt(tester.centerOf(square));
        await tester.pumpAndSettle();
      }
      expect(tester.currentMove, 'e4');
    });

    testWidgets('can be found by its group', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openAt('/settings/board');
      expect(find.byTooltip('Petrol'), findsOneWidget);
      await tester.tapAndSettle(find.widgetWithText(ChoiceChip, 'Wood'));
      expect(find.byTooltip('Petrol'), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Wood 3'));
      expect(find.text('Wood 3 · Merida'), findsOneWidget);
      expect(settings(tester).colorScheme, isNot(BoardDesign.petrol.scheme));
    });

    testWidgets('can be a surprise', (tester) async {
      await tester.startApp();
      await tester.openAt('/settings/board?show=pieces');
      await tester.tap(find.byTooltip('Surprise me'));
      await tester.pumpAndSettle();
      expect(settings(tester).colorScheme, isNot(BoardDesign.petrol.scheme));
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
