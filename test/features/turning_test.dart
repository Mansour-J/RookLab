import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/features/play/turning.dart';

import '../support/app.dart';
import '../support/chess.dart';

/// White can promote on b8, and Black on g1.
const _promotions = '7k/1P6/8/8/8/8/6p1/K7 w - - 0 1';

extension on WidgetTester {
  PlayController get play => container().read(playProvider.notifier);
  PlayState get game => container().read(playProvider)!;

  Future<void> startPeople(
    Turning turning, {
    TimeControl? timeControl,
    Position from = Chess.initial,
    Size screen = Screens.phone,
  }) async {
    await startApp(screen: screen);
    await openScreen('Play');
    await container().read(turningProvider.notifier).select(turning);
    play.start(
      GameSetup.between(
        white: const Person('Ada'),
        black: const Person('Charles'),
        timeControl: timeControl,
      ),
      userName: 'You',
      from: from,
    );
    await pumpAndSettle();
  }

  /// Stops the clock, because a test may not leave a timer behind.
  Future<void> endGame() async {
    play.close();
    await pumpAndSettle();
  }

  /// Who has their name below the board.
  String get below {
    final board = getCenter(find.byType(Chessboard)).dy;
    return ['Ada', 'Charles'].singleWhere((name) => getCenter(find.text(name)).dy > board);
  }

  /// Whether the pieces stand upright for whoever sits on the other side of the board.
  bool get arePiecesTurned {
    final Chessboard(:settings, :controller, :orientation) = widget(find.byType(Chessboard));
    return settings.pieceOrientationBehavior == PieceOrientationBehavior.sideToPlay &&
        controller!.game.sideToMove == orientation.opposite;
  }

  /// Whether the name and the clock above the board can be read from the other side.
  bool get isHeaderTurned =>
      widget<RotatedBox>(find.ancestor(of: find.text('Charles'), matching: find.byType(RotatedBox)))
          .quarterTurns ==
      2;

  /// Chooses what a pawn becomes: the first is the queen, which is on the square itself.
  Future<void> promote(Square square, {required int step}) async {
    final toCentre = centerOf(square).dy < getCenter(find.byType(Chessboard)).dy ? 1 : -1;
    final size = getSize(find.byType(Chessboard)).width / 8;
    await tapAt(centerOf(square) + Offset(0, toCentre * step * size));
    await pumpAndSettle();
  }
}

void main() {
  testWidgets('nothing turns at first', (tester) async {
    await tester.startApp();
    expect(tester.container().read(turningProvider), Turning.nothing);
    await tester.startPeople(Turning.nothing);
    await tester.tapMoves(['e2e4']);
    expect((tester.orientation, tester.below), (Side.white, 'Ada'));
    expect(tester.arePiecesTurned, isFalse);
    expect(tester.isHeaderTurned, isFalse);
  });

  testWidgets('the board turns to whoever has to move', (tester) async {
    await tester.startPeople(Turning.board);
    expect((tester.orientation, tester.below), (Side.white, 'Ada'));
    await tester.tapMoves(['e2e4']);
    expect((tester.orientation, tester.below), (Side.black, 'Charles'));
    await tester.dragMove('e7e5');
    expect((tester.orientation, tester.below), (Side.white, 'Ada'));
    expect(tester.game.line.line, 'e4 e5');
    expect(tester.arePiecesTurned, isFalse);

    // Looking back turns nothing, and neither does coming back.
    await tester.tapMoves(['g1f3']);
    await tester.tapAndSettle(find.byTooltip('Back'));
    expect((tester.orientation, tester.below), (Side.black, 'Charles'));
    await tester.tapAndSettle(find.text('Back to the game'));
    expect((tester.orientation, tester.below), (Side.black, 'Charles'));
    await tester.tapAndSettle(find.byTooltip('Take back'));
    expect((tester.orientation, tester.below), (Side.white, 'Ada'));
  });

  testWidgets('it stays as it was after the last move', (tester) async {
    await tester.startPeople(Turning.board);
    await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
    expect(find.text('Black wins'), findsOneWidget);
    expect((tester.orientation, tester.below), (Side.black, 'Charles'));
    await tester.tapAndSettle(find.text('Rematch'));
    expect((tester.orientation, tester.below), (Side.white, 'Charles'));
  });

  testWidgets('the pieces turn, and the name above them can be read from there', (tester) async {
    await tester.startPeople(Turning.pieces);
    expect(tester.arePiecesTurned, isFalse);
    expect(tester.isHeaderTurned, isTrue);
    await tester.tapMoves(['e2e4']);
    expect(tester.arePiecesTurned, isTrue);
    // The board itself stays.
    expect((tester.orientation, tester.below), (Side.white, 'Ada'));
    await tester.dragMove('e7e5');
    expect(tester.game.line.line, 'e4 e5');
    expect(tester.arePiecesTurned, isFalse);
    await tester.dragMove('g1f3');
    await tester.tapMoves(['b8c6', 'f1b5']);
    expect(tester.game.line.line, 'e4 e5 Nf3 Nc6 Bb5');

    // The other position has the other side to move, but it is still the turn of Black.
    await tester.tapAndSettle(find.byTooltip('Back'));
    expect(tester.arePiecesTurned, isTrue);
    await tester.tapAndSettle(find.byTooltip('Back'));
    expect(tester.arePiecesTurned, isTrue);
    await tester.tapAndSettle(find.text('Back to the game'));
    await tester.tapMoves(['a7a6']);
    expect(tester.game.line.moves, hasLength(6));
    expect(tester.arePiecesTurned, isFalse);
  });

  testWidgets('the pieces stay as they were after the last move', (tester) async {
    await tester.startPeople(Turning.pieces);
    await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
    expect(find.text('Black wins'), findsOneWidget);
    expect(tester.arePiecesTurned, isTrue);
  });

  testWidgets('a pawn becomes what was chosen, whatever turns', (tester) async {
    for (final turning in Turning.values) {
      await tester.startPeople(turning, from: positionFrom(_promotions));
      await tester.tapMoves(['b7b8']);
      await tester.promote(Square.b8, step: 1);
      expect(tester.game.line.line, 'b8=N', reason: '$turning');
      await tester.dragMove('g2g1');
      await tester.promote(Square.g1, step: 2);
      expect(tester.game.line.line, 'b8=N g1=R+', reason: '$turning');
    }
  });

  testWidgets('moves can be typed, whatever turns', (tester) async {
    for (final turning in Turning.values) {
      await tester.startPeople(turning, screen: Screens.desktop);
      await tester.tapAndSettle(find.byType(TextField));
      for (final move in ['e4', 'e5', 'Nf3']) {
        // Without going back to the field, which is below whoever has to move.
        await tester.typeMove(move);
      }
      expect(tester.game.line.line, 'e4 e5 Nf3', reason: '$turning');
      await tester.tapMoves(['b8c6']);
      expect(tester.game.line.moves, hasLength(4));
    }
  }, variant: windows);

  testWidgets('something else can turn during the game', (tester) async {
    await tester.startPeople(Turning.nothing);
    await tester.tapMoves(['e2e4']);
    await tester.chooseFromMenu('The board');
    expect(tester.orientation, Side.black);
    await tester.chooseFromMenu('The pieces');
    expect((tester.orientation, tester.arePiecesTurned), (Side.white, true));
    // It stays like that for the next game.
    await tester.startApp();
    expect(tester.container().read(turningProvider), Turning.pieces);
  });

  testWidgets('each is warned once that the time is running out', (tester) async {
    for (final turning in Turning.values) {
      await tester.startPeople(turning, timeControl: const TimeControl(1, 0));
      await tester.tapMoves(['e2e4', 'e7e5']);
      sounds.takePlayed();
      int warnings() => sounds.takePlayed().where((sound) => sound == 'wood/lowTime').length;
      Future<void> think(int seconds) async {
        for (var second = 0; second < seconds; second++) {
          await tester.pump(const Duration(seconds: 1));
        }
      }

      await think(35);
      expect(warnings(), 0, reason: '$turning');
      await think(10);
      expect(warnings(), 1, reason: '$turning');
      await tester.tapMoves(['g1f3']);
      await think(45);
      expect(warnings(), 1, reason: '$turning');
      // From here on both know it, and the two have changed places again.
      await tester.tapMoves(['g8f6']);
      await think(2);
      await tester.tapMoves(['f3g1']);
      await think(2);
      expect(warnings(), 0, reason: '$turning');
      await tester.endGame();
    }
  });

  testWidgets('a game against the computer has nothing to turn', (tester) async {
    await tester.startApp();
    await tester.container().read(turningProvider.notifier).select(Turning.pieces);
    await tester.openScreen('Play');
    tester.play.start(
      const GameSetup(opponent: MaiaOpponent(1500), side: Side.white, timeControl: null),
      userName: 'You',
    );
    await tester.pumpAndSettle();
    await tester.tapMoves(['e2e4']);
    expect(tester.arePiecesTurned, isFalse);
    expect(
      tester
          .widget<RotatedBox>(
            find.ancestor(of: find.text('Maia 1500'), matching: find.byType(RotatedBox)),
          )
          .quarterTurns,
      0,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byTooltip('More'));
    expect(find.text('What turns after a move'), findsNothing);
    await tester.pressKey(LogicalKeyboardKey.escape);
  });
}
