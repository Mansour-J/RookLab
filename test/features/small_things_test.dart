// What makes the ways through the app shorter, one test for each.
import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/notation/flowing_moves.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/play.dart';

void main() {
  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    testWidgets('on a $name the engine has its name, and the board can be turned', (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final textSize in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = textSize;
        await tester.startApp(screen: screen);
        final engineSwitch = find.widgetWithText(OutlinedButton, 'Engine');
        expect(engineSwitch.hitTestable(), findsOneWidget);
        Color? fill() => tester
            .widget<OutlinedButton>(engineSwitch)
            .style!
            .backgroundColor!
            .resolve(const <WidgetState>{});
        final off = tester.getSize(engineSwitch);
        expect(fill(), Colors.transparent);
        await tester.tapAndSettle(engineSwitch);
        expect(fill(), Theme.of(tester.element(engineSwitch)).colorScheme.primaryContainer);
        expect(
          find.descendant(of: engineSwitch, matching: find.byIcon(Icons.check)),
          findsOneWidget,
        );
        expect(tester.getSize(engineSwitch), off, reason: 'nothing moves');
        await tester.tapAndSettle(engineSwitch);

        // A button if there is room for it, and otherwise in the menu.
        final orientation = tester.orientation;
        if (find.byTooltip('Flip board').hitTestable().evaluate().isNotEmpty) {
          await tester.tapAndSettle(find.byTooltip('Flip board'));
        } else {
          await tester.chooseFromMenu('Flip board');
        }
        expect(tester.orientation, orientation.opposite, reason: '$textSize');
      }
    });
  }

  group('during a game on a phone', () {
    final line = find.byType(FlowingMoves);

    testWidgets('the latest moves are in one line, which leads to them', (tester) async {
      await tester.startPlaying(answers: ['e7e5', 'b8c6']);
      expect(line, findsNothing);
      for (final move in ['e2e4', 'g1f3']) {
        await tester.tapMoves([move]);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      }
      expect(tester.moves, 'e4 e5 Nf3 Nc6');
      expect(line.hitTestable(), findsOneWidget);
      expect(tester.getSize(line).height, FlowingMoves.lineHeight);
      await tester.tapAndSettle(find.descendant(of: line, matching: find.textContaining('e4')));
      expect(tester.game.game.moves, hasLength(1));
      // It has all of the game, so there is a way back.
      await tester.tapAndSettle(find.descendant(of: line, matching: find.textContaining('c6')));
      expect(tester.game.game.isAtEnd, isTrue);
      await tester.stopPlaying();
    });

    testWidgets('a long game ends in sight', (tester) async {
      await tester.startPlaying(
        from: readGame('1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 *').game.toEnd().position,
        answers: ['f8e7', 'd7d6', 'c8g4', 'g8f6', 'h7h6', 'a8b8'],
      );
      for (final move in ['b5a4', 'd2d3', 'c2c3', 'b1d2', 'h2h3', 'a2a3']) {
        await tester.tapMoves([move]);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      }
      final last = find.descendant(of: line, matching: find.textContaining('b8'));
      expect(last.hitTestable(), findsOneWidget);
      await tester.stopPlaying();
    });

    testWidgets('there is none where there is no room', (tester) async {
      await tester.startPlaying(screen: Screens.smallPhone, answers: ['e7e5']);
      await tester.tapMoves(['e2e4']);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(line, findsNothing);
      expect(find.byTooltip('Hint').hitTestable(), findsOneWidget);
      await tester.stopPlaying();
    });
  });

  group('in a report', () {
    Future<String> open(WidgetTester tester, {Size screen = Screens.phone}) async {
      await tester.startApp(screen: screen);
      final id = tester.addOperaGame();
      tester.library.setSide(id, Side.black);
      await tester.openAt('/games/$id');
      return id;
    }

    int ply(WidgetTester tester, String id) =>
        tester.container().read(reportProvider(id))!.game.moves.length;

    testWidgets('swiping goes through the moves', (tester) async {
      final id = await open(tester);
      final before = ply(tester, id);
      await tester.fling(find.byType(BoardView), const Offset(-200, 0), 1000);
      await tester.pumpAndSettle();
      expect(ply(tester, id), before + 1);
      await tester.fling(find.byType(BoardView), const Offset(200, 0), 1000);
      await tester.pumpAndSettle();
      expect(ply(tester, id), before);
    });

    testWidgets('holding an arrow goes on', (tester) async {
      final id = await open(tester);
      final before = ply(tester, id);
      final finger = await tester.startGesture(tester.getCenter(find.byTooltip('Next move')));
      await tester.pump(const Duration(milliseconds: 460));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 110));
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(ply(tester, id), before + 5);
    });

    testWidgets('the wheel goes through the moves', variant: windows, (tester) async {
      final id = await open(tester, screen: Screens.desktop);
      final before = ply(tester, id);
      final mouse = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(tester.getCenter(find.byType(BoardView)));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
      await tester.pumpAndSettle();
      expect(ply(tester, id), before + 1);
    });
  });

  testWidgets('a game can be loaded from a file', (tester) async {
    var text = operaGame;
    await tester.startApp(
      screen: Screens.desktop,
      overrides: [
        choosePgnFilesProvider.overrideWithValue(
          () async => [(name: 'Game.pgn', bytes: utf8.encode(text))],
        ),
      ],
    );
    await tester.chooseFromMenu('Load a game or position');
    await tester.tapAndSettle(find.text('Choose files'));
    expect(find.textContaining('Paul Morphy'), findsWidgets);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Load'));
    expect(find.byType(BoardScreen), findsOneWidget);
    expect(tester.piecesOnBoard, isNotEmpty);

    // What is no game says so.
    text = 'nothing';
    await tester.chooseFromMenu('Load a game or position');
    await tester.tapAndSettle(find.text('Choose files'));
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Load')).enabled, isFalse);
  });

  testWidgets('the moves in the openings have headings', (tester) async {
    await tester.startApp(onBoard: false);
    await tester.openAt('/training/openings');
    for (final heading in ['Move', 'Played', 'White won, drawn, Black won']) {
      expect(find.text(heading), findsOneWidget, reason: heading);
    }
  });

  testWidgets('a repertoire has the king of its side', (tester) async {
    await tester.startApp(onBoard: false);
    final repertoires = tester.container().read(savedRepertoiresProvider.notifier);
    for (final side in Side.values) {
      repertoires.add(side.name, Repertoire(side, readGame('1. e4 *').game));
    }
    await tester.openAt('/training/repertoire');
    expect(find.text('○'), findsNothing);
    expect(find.text('●'), findsNothing);
    expect(find.text('white'), findsOneWidget);
    expect(find.text('black'), findsOneWidget);
  });
}
