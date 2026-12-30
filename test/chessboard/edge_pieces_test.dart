import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/edge_pieces.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';
import '../support/chess.dart';

final _android = TargetPlatformVariant.only(TargetPlatform.android);
final _others = TargetPlatformVariant.all(excluding: {TargetPlatform.android});

/// What Android was last told, in logical pixels. Null if it was never told anything.
List<Rect>? _areas;

/// A device where a swipe that starts within 30 pixels of the left or the right edge leads back.
void _useGestures(WidgetTester tester) {
  tester.view.systemGestureInsets = const FakeViewPadding(left: 60, right: 60, bottom: 64);
  addTearDown(tester.view.resetSystemGestureInsets);

  _areas = null;
  const channel = MethodChannel('app.rooklab/back_gesture');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    expect(call.method, 'exclude');
    _areas = [
      for (final area in call.arguments as List)
        if (area case [final int left, final int top, final int right, final int bottom])
          Rect.fromLTRB(left / 2, top / 2, right / 2, bottom / 2),
    ];
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

/// The squares of the board where the swipe does not lead back.
Set<Square> _excluded(WidgetTester tester) => {
  for (final square in Square.values)
    if (_areas!.any((area) => area.contains(tester.centerOf(square)))) square,
};

const _white = {Square.a1, Square.a2, Square.h1, Square.h2};
const _black = {Square.a7, Square.a8, Square.h7, Square.h8};

void main() {
  testWidgets('are those of the player to move', variant: _android, (tester) async {
    _useGestures(tester);
    await tester.startApp();
    expect(_excluded(tester), _white);
    await tester.tapMoves(['e2e4']);
    expect(_excluded(tester), _black);
    await tester.tapAndSettle(find.byTooltip('Flip board'));
    expect(_excluded(tester), _black);
    await tester.tapMoves(['a7a5', 'h2h4']);
    expect(_excluded(tester), {Square.a5, Square.a8, Square.h7, Square.h8});
    // Checkmate, so nobody can move.
    await tester.show(Game().playAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']));
    expect(_areas, isEmpty);
  });

  testWidgets('are asked for up to the edge of the screen, but no higher than they are', (
    tester,
  ) async {
    _useGestures(tester);
    // The squares are 47 pixels, which leaves room for the border.
    await tester.startApp(screen: const Size(411, 900));
    final board = tester.getRect(find.byType(Chessboard));
    expect(board.left, greaterThan(0));
    expect(_areas, hasLength(4));
    expect(_areas, contains(Rect.fromLTRB(0, board.bottom - 47, board.left + 47, board.bottom)));
    expect(
      _areas,
      contains(Rect.fromLTRB(board.right - 47, board.bottom - 94, 411, board.bottom - 47)),
    );
  }, variant: _android);

  testWidgets('are only those near an edge', variant: _android, (tester) async {
    _useGestures(tester);
    // There is a margin of 24 pixels on both sides.
    storePreferences({PreferenceKey.boardBorder.storageKey: 'hidden'});
    await tester.startApp(screen: Screens.tablet);
    expect(_excluded(tester), {Square.a1, Square.a2, Square.h1, Square.h2});

    // On its side, a phone has the navigation on the left, and the moves on the right.
    await tester.startApp(screen: Screens.phoneSideways);
    expect(_excluded(tester), isEmpty);
  });

  testWidgets('follow the board when it moves', variant: _android, (tester) async {
    _useGestures(tester);
    await tester.startApp();
    final before = tester.centerOf(Square.a1);
    // The keyboard comes up.
    tester.view.viewInsets = const FakeViewPadding(bottom: 700);
    await tester.pumpAndSettle();
    expect(tester.centerOf(Square.a1), isNot(before));
    expect(_excluded(tester), _white);
    tester.resizeTo(Screens.smallPhone);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(_excluded(tester), _white);
  });

  testWidgets('only matter while the board is in front', variant: _android, (tester) async {
    _useGestures(tester);
    await tester.startApp();
    await tester.openScreen('Settings');
    expect(_areas, isEmpty);
    await tester.openBoard();
    expect(_excluded(tester), _white);
    await tester.chooseFromMenu('Load a game or position');
    expect(_areas, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_excluded(tester), _white);
    await tester.pumpWidget(const SizedBox());
    expect(_areas, isEmpty);
  });

  testWidgets('of all boards on the screen count', variant: _android, (tester) async {
    _useGestures(tester);
    Widget boards({required bool hasSecond}) => Align(
      alignment: Alignment.topLeft,
      child: Column(
        textDirection: TextDirection.ltr,
        children: [
          for (final corner in [Square.a1, if (hasSecond) Square.a8])
            EdgePieces(
              pieces: SquareSet.fromSquare(corner),
              orientation: Side.white,
              child: const SizedBox.square(dimension: 80),
            ),
        ],
      ),
    );
    tester.resizeTo(Screens.phone);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(boards(hasSecond: true));
    expect(_areas, const [Rect.fromLTRB(0, 70, 10, 80), Rect.fromLTRB(0, 80, 10, 90)]);
    await tester.pumpWidget(boards(hasSecond: false));
    expect(_areas, const [Rect.fromLTRB(0, 70, 10, 80)]);
  });

  group('do not matter', () {
    testWidgets('where the board does not reach the edges', variant: _android, (tester) async {
      _useGestures(tester);
      for (final screen in [Screens.phoneSideways, Screens.tabletSideways]) {
        await tester.startApp(screen: screen);
        await tester.tapMoves(['e2e4']);
        expect(_areas, isNull, reason: '$screen');
      }
    });

    testWidgets('without the gesture', variant: _android, (tester) async {
      _useGestures(tester);
      tester.view.systemGestureInsets = FakeViewPadding.zero;
      await tester.startApp();
      await tester.tapMoves(['e2e4']);
      expect(_areas, isNull);
    });

    testWidgets('on other platforms', variant: _others, (tester) async {
      _useGestures(tester);
      await tester.startApp();
      await tester.tapMoves(['e2e4']);
      expect(_areas, isNull);
    });
  });
}
