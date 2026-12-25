import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_list.dart';

import '../../support/app.dart';
import '../../support/chess.dart';

/// A game of 100 moves for each side.
final _longGame = Game().playAll([for (var i = 0; i < 50; i++) ...knightsOutAndBack]);

/// The same, with comments of very different lengths after some of the moves.
final _annotatedGame = readGame(
  writePgn(_longGame).replaceAllMapped(
    RegExp(r'(\d+)\. ♞f3'),
    (move) => '${move[0]} {${'word ' * (int.parse(move[1]!) * 37 % 120)}}',
  ),
).game.toEnd();

void main() {
  testWidgets('has room for the current move in a small window', variant: windows, (tester) async {
    for (final screen in const [Size(800, 600), Size(1024, 640), Size(640, 800)]) {
      await tester.startApp(screen: screen);
      await tester.tapMoves(['e2e4', 'e7e5', 'g1f3']);
      expect(tester.currentMove, '♞f3', reason: '$screen');
    }
  });

  testWidgets('goes to the move that is tapped, also in a variation', (tester) async {
    await tester.startApp(screen: Screens.tabletSideways);
    await tester.show(readGame('1. e4 (1. d4 Nf6 2. c4 (2. Nf3 g6) 2... g6) 1... c5 2. Nf3').game);
    expect(tester.currentMove, isNull);
    for (final (move, position) in [
      ('c5', 'rnbqkbnr/pp1ppppp/8/2p5/4P3/8/PPPP1PPP/RNBQKBNR'),
      ('2. c4', 'rnbqkb1r/pppppppp/5n2/8/2PP4/8/PP2PPPP/RNBQKBNR'),
      ('2. ♞f3', 'rnbqkb1r/pppppppp/5n2/8/3P4/5N2/PPP1PPPP/RNBQKB1R'),
      ('♞f3', 'rnbqkbnr/pp1ppppp/8/2p5/4P3/5N2/PPPP1PPP/RNBQKB1R'),
    ]) {
      await tester.tapAndSettle(find.text(move));
      expect(tester.currentMove, move);
      expect(tester.piecesOnBoard, position);
    }
  });

  testWidgets('tells who played, where and when, and how it ended', (tester) async {
    await tester.startApp(screen: Screens.tabletSideways);
    await tester.show(
      readGame('''
[Event "Candidates"]
[Site "?"]
[Date "1959.10.??"]
[White "Tal, Mikhail"]
[Black "Fischer, Robert James"]
[Result "1/2-1/2"]

1. e4 1/2-1/2''').game,
    );
    expect(find.text('Tal, Mikhail – Fischer, Robert James'), findsOneWidget);
    expect(find.text('Candidates, 1959-10'), findsOneWidget);
    expect(find.text('½–½'), findsOneWidget);
  });

  testWidgets('leaves out what is not known about a game', (tester) async {
    await tester.startApp(screen: Screens.tabletSideways);
    await tester.show(readGame('[White "Anderssen"]\n[Date "????.??.??"]\n\n1. e4 e5 *').game);
    expect(find.text('Anderssen'), findsOneWidget);
    final texts = tester.widgetList<Text>(
      find.descendant(of: find.byType(MoveList), matching: find.byType(Text)),
    );
    expect(texts.map((text) => text.data ?? text.textSpan!.toPlainText()), [
      'Anderssen',
      '1.',
      'e4',
      'e5',
    ]);
  });

  for (final (name, game) in [('a long game', _longGame), ('comments', _annotatedGame)]) {
    for (final (screen, size) in [
      ('small phone', Screens.smallPhone),
      ('phone held sideways', Screens.phoneSideways),
      ('desktop', Screens.desktop),
    ]) {
      testWidgets('keeps the current move in sight with $name on a $screen', (tester) async {
        await tester.startApp(screen: size);
        await tester.show(game);
        expect(game.moves.last.number, 100);
        expect(tester.currentMove, '♞g8');

        final board = tester.container().read(boardControllerProvider.notifier);
        // Near and far, up and down.
        for (final index in [198, 180, 20, 21, 60, 3, 150, 0]) {
          board.goTo(game.moves[index]);
          await tester.pumpAndSettle();
          expect(tester.currentMove, game.moves[index].figurine, reason: 'move $index');
        }
        await tester.tapAndSettle(find.byTooltip('To the end'));
        expect(tester.currentMove, '♞g8');
        await tester.tapAndSettle(find.byTooltip('To the start'));
        expect(find.text('1.').first.hitTestable(), findsOneWidget);
      });
    }
  }

  testWidgets('keeps the current move in sight when the screen is turned', (tester) async {
    await tester.startApp();
    await tester.show(_longGame);
    tester.container().read(boardControllerProvider.notifier).goTo(_longGame.moves[100]);
    await tester.pumpAndSettle();
    for (final screen in [Screens.phoneSideways, Screens.smallPhone, Screens.desktop]) {
      tester.resizeTo(screen);
      await tester.pumpAndSettle();
      expect(tester.currentMove, '♞f3', reason: '$screen');
    }
  });

  testWidgets('opens at the current move when it was away', (tester) async {
    await tester.startApp();
    await tester.show(_longGame);
    await tester.openScreen('Settings');
    tester.container().read(boardControllerProvider.notifier).goTo(_longGame.moves[40]);
    await tester.openScreen('Board');
    expect(tester.currentMove, '♞f3');
  });

  testWidgets('can be scrolled without being pulled back', (tester) async {
    await tester.startApp();
    await tester.show(_longGame);
    await tester.drag(find.byType(MoveList), const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(tester.currentMove, isNull);
    await tester.tapAndSettle(find.byTooltip('Previous move'));
    expect(tester.currentMove, '♞g1');
  });

  testWidgets('says moves in words to screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.startApp(screen: Screens.tabletSideways);
    await tester.show(readGame('1. Nf3! (1. b3 e5) 1... d5').game.forward());
    expect(
      tester.getSemantics(find.text('♞f3!')),
      isSemantics(
        label: '1. knight f3, good move',
        isButton: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('d5')),
      isSemantics(label: '1… d5', isButton: true, isSelected: false, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.text('1. b3')),
      isSemantics(label: '1. b3', isLink: true, isSelected: false, hasTapAction: true),
    );
    semantics.dispose();
  });
}
