import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';

import '../../support/app.dart';
import '../../support/chess.dart';
import '../../support/contrast.dart';

extension on WidgetTester {
  Position get position => container().read(boardControllerProvider).game.position;

  List<(Square, Square)> get arrows => [
    for (final arrow in widget<Chessboard>(find.byType(Chessboard)).shapes.whereType<Arrow>())
      (arrow.orig, arrow.dest),
    for (final (:from, :to, color: _) in widget<BoardView>(find.byType(BoardView)).marks.moves)
      (from, to),
  ];

  Future<void> finishSearch(String move) async {
    engine
      ..report(14, ['cp 20 pv $move'])
      ..finish();
    await pumpAndSettle();
  }

  Future<void> openEditor() async {
    container().read(routerProvider).go('/board/editor');
    await pumpAndSettle();
  }

  Future<void> tapSquare(Square square) async {
    final board = getRect(find.byType(ChessboardEditor));
    final size = board.width / 8;
    await tapAt(board.topLeft + Offset((square.file + 0.5) * size, (7 - square.rank + 0.5) * size));
    await pumpAndSettle();
  }
}

void main() {
  group('the threat', () {
    testWidgets('is what the other side would play, without the engine panel', (tester) async {
      await tester.startApp();
      await tester.show(gameFrom(Chess.initial.fen, ['e2e4', 'e7e5']));
      await tester.chooseFromMenu('Show the threat');
      expect(find.text('Looking for the threat…'), findsOneWidget);
      await tester.finishSearch('d8h4');
      expect(find.text('Threat: ♛h4'), findsOneWidget);
      expect(tester.arrows, [(Square.d8, Square.h4)]);

      // A position that was looked at before needs no engine.
      await tester.tapAndSettle(find.byTooltip('Previous move'));
      await tester.finishSearch('d2d4');
      await tester.tapAndSettle(find.byTooltip('Next move'));
      expect(find.text('Threat: ♛h4'), findsOneWidget);

      await tester.chooseFromMenu('Show the threat');
      expect(tester.arrows, isEmpty);
      expect(engine.isClosed, isTrue);
    });

    testWidgets('comes before the best move, and both are shown', (tester) async {
      await tester.startApp();
      await tester.container().read(threatIsShownProvider.notifier).select(true);
      await tester.tapAndSettle(find.widgetWithText(OutlinedButton, 'Engine'));
      expect(engine.go, startsWith('go depth 14'));
      await tester.finishSearch('e7e5');
      expect(engine.go, 'go depth 20');
      engine.report(12, ['cp 35 pv e2e4', 'cp 28 pv d2d4', 'cp 20 pv c2c4']);
      await tester.pumpAndSettle();
      expect(tester.arrows, unorderedEquals([(Square.e7, Square.e5), (Square.e2, Square.e4)]));
    });

    testWidgets('does not exist in check', (tester) async {
      await tester.startApp();
      await tester.container().read(threatIsShownProvider.notifier).select(true);
      await tester.show(gameFrom('4k3/8/8/8/8/8/8/4RK2 b - - 0 1'));
      expect(find.text('No threat here'), findsOneWidget);
      expect(tester.arrows, isEmpty);
    });
  });

  group('the board editor', () {
    testWidgets('sets up a position and opens it', (tester) async {
      await tester.startApp();
      await tester.chooseFromMenu('Set up a position');
      await tester.tapAndSettle(find.text('Empty board'));
      final open = find.widgetWithText(FilledButton, 'Open on the board');
      expect(tester.widget<FilledButton>(open).onPressed, isNull);
      for (final (piece, square) in [
        ('White king', Square.e1),
        ('Black king', Square.e8),
        ('White rook', Square.h1),
      ]) {
        await tester.tapAndSettle(find.byTooltip(piece));
        await tester.tapSquare(square);
      }
      await tester.tapAndSettle(find.widgetWithText(FilterChip, 'White O-O'));
      await tester.ensureVisible(open);
      await tester.tapAndSettle(open);
      expect(tester.position.fen, '4k3/8/8/8/8/8/8/4K2R w K - 0 1');

      // That was one change, which can be undone.
      await tester.tapAndSettle(find.byTooltip('Undo'));
      expect(tester.position, Chess.initial);
    });

    testWidgets('moves pieces, and throws them off the board', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openEditor();
      final board = tester.getRect(find.byType(ChessboardEditor));
      final size = board.width / 8;
      Offset at(int file, int rank) =>
          board.topLeft + Offset((file + 0.5) * size, (7 - rank + 0.5) * size);
      await tester.dragFrom(at(4, 1), Offset(0, -2 * size));
      await tester.pumpAndSettle();
      await tester.dragFrom(at(3, 0), Offset(0, 3 * size));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Open on the board'));
      expect(tester.position.fen, 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNB1KBNR w KQkq - 0 1');
    });

    testWidgets('has nothing beside the board, however far the tools are scrolled', (tester) async {
      await tester.startApp(screen: Screens.smallPhone);
      await tester.openEditor();
      final board = tester.getRect(find.byType(ChessboardEditor));
      expect(board.left, greaterThan(20));
      for (var i = 0; i < 4; i++) {
        final beside = Rect.fromLTRB(0, board.top, board.left, board.bottom);
        expect(await colorsIn(tester, beside.deflate(1)), hasLength(1), reason: 'step $i');
        await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -70));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('leads to a game from there', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openEditor();
      await tester.tapAndSettle(find.text('Black to move'));
      await tester.tapAndSettle(find.text('Play against the computer'));
      expect(find.text('Play from a position'), findsOneWidget);
    });
  });

  group('Chess960', () {
    testWidgets('starts on the board, and castles like everywhere', (tester) async {
      await tester.startApp();
      await tester.chooseFromMenu('New Chess960 game');
      expect(Chess960.numberOf(tester.position), isNotNull);

      await tester.show(gameFrom('4k3/8/8/8/8/8/8/R4K1R w HA - 0 1'));
      sounds.takePlayed();
      await tester.tapMoves(['f1h1']);
      expect(tester.position.board.kingOf(Side.white), Square.g1);
      expect(sounds.takePlayed(), isNotEmpty);
    });

    testWidgets('can be played against Stockfish, and is kept', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openScreen('Play');
      expect(find.text('Chess960'), findsNothing);
      await tester.tapAndSettle(find.text('Stockfish'));
      await tester.tapAndSettle(find.text('Chess960'));
      await tester.tapAndSettle(find.text('White'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
      final state = tester.container().read(playProvider)!;
      expect(state.setup.opponent, isA<StockfishOpponent>());
      expect(Chess960.numberOf(state.game.start.position), isNotNull);
      tester.container().read(playProvider.notifier).close();
      await tester.pumpAndSettle();
    });
  });
}
