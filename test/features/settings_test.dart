import 'dart:io';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' show Square;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_background.dart';
import 'package:rooklab/chessboard/board_design.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/design/app_colors.dart';
import 'package:rooklab/features/settings/theme_mode.dart';
import 'package:rooklab/signals/signals.dart';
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

BoardDesign _boardNamed(String name) =>
    BoardDesign.values.firstWhere((design) => design.name == name);

void main() {
  testWidgets('everything looks and sounds as it should until something is chosen', (tester) async {
    await tester.startApp();
    final container = tester.container();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(container.read(appColorsProvider), AppColors.blue);
    expect(container.read(boardDesignProvider).label, 'Wood 9');
    expect(container.read(boardBorderProvider), isTrue);
    expect(container.read(pieceDesignProvider), PieceDesign.cburnett);
    expect(container.read(coordinatesProvider), isTrue);
    expect(container.read(moveSpeedProvider), MoveSpeed.normal);
    expect(container.read(soundIsOnProvider), isTrue);
    expect(container.read(soundSetProvider), SoundSet.wood);
  });

  group('the theme', () {
    testWidgets('is dark until another is chosen, whatever the system has', (tester) async {
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      for (final system in Brightness.values) {
        tester.platformDispatcher.platformBrightnessTestValue = system;
        await tester.startApp();
        expect(_brightness(tester), Brightness.dark);
      }
      await tester.openAt('/settings/appearance');
      expect(_selectedTheme(tester), ThemeMode.dark);
    });

    testWidgets('can follow the system', (tester) async {
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.startApp();
      await tester.openAt('/settings/appearance');
      await tester.tapAndSettle(find.text('System'));
      expect(_selectedTheme(tester), ThemeMode.system);
      for (final system in Brightness.values) {
        tester.platformDispatcher.platformBrightnessTestValue = system;
        await tester.pumpAndSettle();
        expect(_brightness(tester), system);
      }
    });

    testWidgets('can be chosen, and is still set after a restart', (tester) async {
      await tester.startApp();
      await tester.openAt('/settings/appearance');
      for (final (label, mode, brightness) in [
        ('Light', ThemeMode.light, Brightness.light),
        ('Dark', ThemeMode.dark, Brightness.dark),
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(_selectedTheme(tester), mode);
        expect(_brightness(tester), brightness);

        await tester.startApp();
        expect(_brightness(tester), brightness, reason: 'after a restart');
        await tester.openAt('/settings/appearance');
        expect(_selectedTheme(tester), mode, reason: 'after a restart');
      }
    });

    for (final damaged in ['sepia', 7]) {
      testWidgets('is dark when "$damaged" is stored', (tester) async {
        storePreferences({_themeKey: damaged});
        await tester.startApp();
        await tester.openAt('/settings/appearance');
        expect(_selectedTheme(tester), ThemeMode.dark);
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
      required bool hasBorder,
      required bool hasCoordinates,
      required MoveSpeed speed,
    }) {
      final actual = settings(tester);
      expect(actual.colorScheme, colors.scheme);
      expect(actual.pieceAssets, pieces.assets);
      // They are on the border if there is one.
      expect(actual.enableCoordinates, hasCoordinates && !hasBorder);
      expect(
        [for (final rim in tester.widgetList<BoardRim>(find.byType(BoardRim))) rim.coordinates],
        [if (hasBorder) hasCoordinates],
      );
      expect(actual.animationDuration, speed.duration);
    }

    testWidgets('looks the way it was chosen, at once and after a restart', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openAt('/settings/board');
      // The preview.
      expectAll(
        tester,
        colors: _boardNamed('wood9'),
        pieces: PieceDesign.cburnett,
        hasBorder: true,
        hasCoordinates: true,
        speed: MoveSpeed.normal,
      );

      await tester.tapAndSettle(find.text('Board').last);
      await tester.tapAndSettle(find.byTooltip('Walnut'));
      expect(find.text('Walnut · Cburnett'), findsOneWidget);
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
      await tester.tapAndSettle(find.text('Border around the board'));
      await tester.tapAndSettle(find.text('Coordinates'));
      await tester.tapAndSettle(find.text('Slow'));

      void expectChosen() => expectAll(
        tester,
        colors: BoardDesign.walnut,
        pieces: PieceDesign.celtic,
        hasBorder: false,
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
      await tester.openAt('/settings/board');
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
        PreferenceKey.boardBorder.storageKey: 'wide',
        PreferenceKey.pieceDesign.storageKey: 7,
        PreferenceKey.coordinates.storageKey: true,
        PreferenceKey.moveSpeed.storageKey: '',
      });
      await tester.startApp();
      expectAll(
        tester,
        colors: _boardNamed('wood9'),
        pieces: PieceDesign.cburnett,
        hasBorder: true,
        hasCoordinates: true,
        speed: MoveSpeed.normal,
      );
    });

    testWidgets('tells screen readers what can be chosen', (tester) async {
      final semantics = tester.ensureSemantics();
      storePreferences({PreferenceKey.boardColors.storageKey: 'plum'});
      await tester.startApp(screen: Screens.tablet);
      await tester.openAt('/settings/board/designs');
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

    testWidgets('has a border with the coordinates, or none', (tester) async {
      // The pieces are always where they are touched.
      Future<void> tapMove(Square from, Square to, String move) async {
        for (final square in [from, to]) {
          await tester.tapAt(tester.centerOf(square));
          await tester.pumpAndSettle();
        }
        expect(tester.currentMove, move);
      }

      await tester.startApp();
      final width = tester.getSize(find.byType(Chessboard)).width;
      expect(tester.widget<BoardRim>(find.byType(BoardRim)).coordinates, isTrue);
      expect(settings(tester).enableCoordinates, isFalse);
      await tapMove(Square.e2, Square.e4, 'e4');

      await tester.openAt('/settings/board');
      final border = find.text('Border around the board');
      await tester.scrollUntilVisible(border, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(border);
      await tester.openBoard();
      expect(tester.getSize(find.byType(Chessboard)).width, greaterThan(width));
      expect(find.byType(BoardRim), findsNothing);
      expect(settings(tester).enableCoordinates, isTrue);
      await tapMove(Square.e7, Square.e5, 'e5');
    });

    testWidgets('has room on a phone held sideways, also with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.startApp(screen: Screens.phoneSideways);
      await tester.openAt('/settings/board/designs');
      for (final group in ['Wood', 'Patterns']) {
        final chip = find.widgetWithText(ChoiceChip, group);
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        // Whatever is chosen has a sign, and is wider with it.
        await tester.tapAndSettle(chip);
        expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
      }
      expect(tester.getSize(find.byType(CustomScrollView)).height, greaterThan(100));
    });

    testWidgets('can be found by its group', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openAt('/settings/board/designs');
      expect(find.byTooltip('Petrol'), findsOneWidget);
      await tester.tapAndSettle(find.widgetWithText(ChoiceChip, 'Wood'));
      expect(find.byTooltip('Petrol'), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Wood 3'));
      expect(find.text('Wood 3 · Cburnett'), findsOneWidget);
      expect(settings(tester).colorScheme, _boardNamed('wood3').scheme);
    });

    testWidgets('can be a surprise', (tester) async {
      await tester.startApp();
      await tester.openAt('/settings/board/designs?show=pieces');
      await tester.tap(find.byTooltip('Surprise me'));
      await tester.pumpAndSettle();
      expect(settings(tester).colorScheme, isNot(_boardNamed('wood9').scheme));
    });
  });

  testWidgets('leads to the privacy policy', (tester) async {
    final site = FakeSite();
    await tester.startApp(overrides: site.overrides);
    await tester.openAt('/settings/about');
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
    await tester.openLicences();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Licences'), findsOneWidget);
  });
}
