import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/pasted_start.dart';

import '../support/app.dart';
import '../support/play.dart';

void main() {
  final use = find.widgetWithText(FilledButton, 'Use this position');

  /// Goes to the choices for a game, and pastes [text] as the start.
  Future<void> paste(WidgetTester tester, String? text, {Size screen = Screens.phone}) async {
    FakeClipboard(tester.binding.defaultBinaryMessenger).text = text;
    await tester.startApp(screen: screen);
    // The engine of the tests does not answer by itself.
    await tester.choose(playFeedbackProvider, false);
    await tester.choose(pauseAtBlundersProvider, false);
    await tester.openScreen('Play');
    await tester.scrollUntilVisible(
      find.byType(PastedStart),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byType(PastedStart));
  }

  bool canUse(WidgetTester tester) => tester.widget<FilledButton>(use).onPressed != null;

  testWidgets('the computer does not play with too many pieces', (tester) async {
    await paste(tester, '4k3/8/8/8/8/P7/PPPPPPPP/4K3 w - - 0 1');
    await tester.tapAndSettle(use);
    expect(find.textContaining('The computer cannot play that.'), findsOneWidget);
    final play = find.widgetWithText(FilledButton, 'Play');
    expect(tester.widget<FilledButton>(play).onPressed, isNull);
    await tester.tapAndSettle(find.byTooltip('Cancel'));
    expect(tester.widget<FilledButton>(play).onPressed, isNotNull);
  });

  testWidgets('a game can begin in a pasted position', (tester) async {
    const fen = '4k3/8/8/8/8/8/4P3/4K3 b - - 5 40';
    await paste(tester, fen);
    await tester.tapAndSettle(use);
    // It is at the top, also after the list was scrolled.
    expect(tester.getRect(find.byType(MiniBoard)).top, greaterThan(0));
    expect(find.text('You make the first move.'), findsOneWidget);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
    expect(tester.orientation, Side.black);
    expect(tester.game.game.position.fen, fen);
    maia.moves.add('e2e4');
    await tester.playAndWait(['e8e7']);
    expect(tester.moves, 'Ke7 e4');
  });

  testWidgets('it can begin where another game stopped', (tester) async {
    await paste(tester, '[White "Somebody"]\n\n1. e4 (1. d4 d5 2. c4) 1... e5 2. Nf3 1-0');
    expect(find.text('A game goes on from its last move.'), findsOneWidget);
    await tester.tapAndSettle(use);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
    expect(tester.orientation, Side.black);
    expect(tester.piecesOnBoard, 'rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R');
    expect(tester.moves, isEmpty);
    // It is a game of its own.
    expect(tester.game.game.tags['White'], 'Maia 1100');
  });

  testWidgets('a game with an illegal move stops before it', (tester) async {
    await paste(tester, '1. e4 e5 2. Ke3 Nf6');
    expect(find.textContaining('so the game stops before it'), findsOneWidget);
    await tester.tapAndSettle(use);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
    expect(tester.piecesOnBoard, 'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR');
  });

  testWidgets('nobody can begin where the game is over', (tester) async {
    for (final (text, reason) in const [
      ('1. f3 e5 2. g4 Qh4#', 'This is checkmate'),
      ('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1', 'This is stalemate'),
      ('8/8/4k3/8/8/4K3/8/8 w - - 0 1', 'Neither side has the pieces to give mate'),
      ('4k3/8/8/8/8/8/8/R3K3 w - - 150 200', 'There were 75 moves'),
    ]) {
      await paste(tester, text);
      expect(find.textContaining(reason), findsOneWidget, reason: text);
      expect(canUse(tester), isFalse, reason: text);
      await tester.tapAndSettle(find.text('Cancel'));
      expect(find.byType(MiniBoard), findsNothing);
    }
  });

  testWidgets('it says what is wrong with a text', (tester) async {
    for (final (text, problem) in const [
      (null, 'There is no text on the clipboard.'),
      ('Hello', 'There is no game or position in this text.'),
      ('4k3/8/8/8/8/8/8/8 w - - 0 1', 'king'),
    ]) {
      await paste(tester, text);
      expect(
        find.descendant(of: find.byType(Notice), matching: find.textContaining(problem)),
        findsOneWidget,
        reason: text,
      );
      expect(canUse(tester), isFalse, reason: text);
    }
    // It can also be typed.
    await tester.enterText(find.byType(TextField), '4k3/8/8/8/8/8/4P3/4K3 w - - 0 1');
    await tester.pumpAndSettle();
    expect(canUse(tester), isTrue);
  });

  testWidgets('it can be a position of Chess960, which Stockfish knows best', (tester) async {
    final start = Chess960.start(0);
    await paste(tester, start.fen, screen: Screens.tablet);
    await tester.tapAndSettle(use);
    final warning = find.textContaining('only Stockfish knows');
    expect(warning, findsOneWidget);
    await tester.tapAndSettle(find.text('Bots'));
    expect(warning, findsOneWidget);
    await tester.tapAndSettle(find.text('Stockfish'));
    expect(warning, findsNothing);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
    await tester.tapMoves(['e2e4']);
    expect(engine.commands, contains('setoption name UCI_Chess960 value true'));
    expect(engine.position, 'position fen ${start.fen} moves e2e4');
    engine.finish('e7e5');
    await tester.letOpponentMove();
    expect(tester.moves, 'e4 e5');
  });
}
