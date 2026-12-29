import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/chessboard/board_sign.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/mini_board.dart';

import '../support/app.dart';
import '../support/contrast.dart';

const _color = Color(0xFFB3261E);
const _sign = BoardSign.icon(Icons.close, _color);
const _number = BoardSign.text('12', _color);

/// On which squares something begins, in the order in which it is drawn.
List<Square> _squares(BoardMarks marks) => [
  for (final shape in marks.shapesOn(Side.white)) (shape as CustomShape).orig,
];

extension on WidgetTester {
  /// Shows [marks] on an empty board.
  Future<void> showMarks(BoardMarks marks, {Side side = Side.white}) async {
    // Its squares have a single colour each.
    storePreferences({'board.colors': 'blue'});
    await startApp();
    final board = MiniBoard(
      fen: '8/8/8/8/8/8/8/8 w - - 0 1',
      size: 400,
      marks: marks,
      orientation: side,
    );
    await pumpWidget(
      UncontrolledProviderScope(
        container: container(),
        child: MaterialApp(home: Center(child: board)),
      ),
    );
  }

  /// The squares on which there is something of the colour of the marks.
  Future<Set<Square>> squaresWithColor({required Side side}) async {
    final board = getRect(find.byType(StaticChessboard));
    final size = board.width / 8;
    final squares = <Square>{};
    for (final square in Square.values) {
      final (column, row) = side == Side.white
          ? (square.file, 7 - square.rank)
          : (7 - square.file, square.rank);
      final area = board.topLeft + Offset(column * size, row * size) & Size.square(size);
      if ((await colorsIn(this, area)).contains(_color)) squares.add(square);
    }
    return squares;
  }
}

void main() {
  test('lines are behind arrows, and signs are in front of both', () {
    final marks = BoardMarks(
      signs: {
        Square.a1: [_sign],
      },
      moves: {(from: Square.b1, to: Square.b8, color: _color)},
      lines: {(from: Square.c1, to: Square.c8, color: _color)},
    );
    expect(_squares(marks), [Square.c1, Square.b1, Square.a1]);
  });

  test('squares can be cleared, together with all that leads over them', () {
    final marks = BoardMarks(
      signs: {
        Square.b2: [_sign],
        Square.h1: [_sign],
      },
      moves: {
        (from: Square.b1, to: Square.c3, color: _color),
        (from: Square.g8, to: Square.b3, color: _color),
      },
      lines: {
        (from: Square.a1, to: Square.d4, color: _color),
        (from: Square.a7, to: Square.d7, color: _color),
      },
      inWords: 'Words',
    );
    final cleared = marks.clearOf({Square.b2, Square.b3});
    expect(cleared.signs.keys, [Square.h1]);
    expect(cleared.moves, {(from: Square.b1, to: Square.c3, color: _color)});
    expect(cleared.lines, {(from: Square.a7, to: Square.d7, color: _color)});
    expect(cleared.inWords, 'Words');
  });

  testWidgets('other arrows on the board are in front of lines, and behind signs', (tester) async {
    await tester.startApp();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: tester.container(),
        child: MaterialApp(
          home: BoardView(
            position: Chess.initial,
            semanticLabel: 'Board',
            arrow: const NormalMove(from: Square.e2, to: Square.e4),
            marks: BoardMarks(
              signs: {
                Square.a1: [_sign],
              },
              moves: {(from: Square.b1, to: Square.b8, color: _color)},
              lines: {(from: Square.c1, to: Square.c8, color: _color)},
            ),
          ),
        ),
      ),
    );
    final shapes = tester.widget<Chessboard>(find.byType(Chessboard)).shapes;
    expect(
      [
        for (final shape in shapes)
          switch (shape) {
            Arrow(:final orig) || CustomShape(:final orig) => orig,
            _ => null,
          },
      ],
      [Square.c1, Square.e2, Square.b1, Square.a1],
    );
  });

  test('there is room for two signs on a square', () {
    final marks = BoardMarks(
      signs: {
        Square.a1: [_sign, _number, _sign],
        Square.b1: [_sign],
      },
    );
    expect(_squares(marks), [Square.a1, Square.a1, Square.b1]);
  });

  test('a king that castles and stays where it is needs no arrow', () {
    final marks = BoardMarks(moves: {(from: Square.g1, to: Square.g1, color: _color)});
    expect(_squares(marks), isEmpty);
  });

  test('what is on a sign can be read', () {
    expect(contrast(_color, Colors.white), greaterThan(4.5));
  });

  for (final side in Side.values) {
    testWidgets('signs leave the corners of the coordinates free, seen from ${side.name}', (
      tester,
    ) async {
      const signs = [_sign, _number];
      await tester.showMarks(BoardMarks(signs: {Square.h1: signs, Square.a8: signs}), side: side);
      final board = tester.getRect(find.byType(StaticChessboard));
      final size = board.width / 8;
      final areas = [
        for (var i = 0; i < 4; i++)
          tester.getRect(find.byType(SignView).at(i)).shift(-board.topLeft),
      ];
      for (final area in areas) {
        expect((Offset.zero & board.size).expandToInclude(area), Offset.zero & board.size);
        // Ranks are at the top on the right of a square, and files at the bottom on the left.
        final isLeft = area.center.dx % size < size / 2;
        final isAbove = area.center.dy % size < size / 2;
        expect(isLeft, isAbove);
      }
    });

    testWidgets('an arrow and a line lead to their squares, seen from ${side.name}', (
      tester,
    ) async {
      const link = (from: Square.b2, to: Square.b6, color: _color);
      const squares = {Square.b2, Square.b3, Square.b4, Square.b5, Square.b6};
      await tester.showMarks(BoardMarks(moves: {link}), side: side);
      expect(await tester.squaresWithColor(side: side), squares);
      await tester.showMarks(BoardMarks(lines: {link}), side: side);
      expect(await tester.squaresWithColor(side: side), squares);
    });
  }

  testWidgets('a sign changes with what it says', (tester) async {
    await tester.showMarks(
      BoardMarks(
        signs: {
          Square.a1: [_sign],
        },
      ),
    );
    final before = await colorsIn(tester, tester.getRect(find.byType(SignView)));
    await tester.showMarks(
      BoardMarks(
        signs: {
          Square.a1: [BoardSign.icon(Icons.add, Color(0xFF1B3FA6))],
        },
      ),
    );
    final after = await colorsIn(tester, tester.getRect(find.byType(SignView)));
    expect(before, contains(_color));
    expect(after, contains(const Color(0xFF1B3FA6)));
    expect(after, isNot(contains(_color)));
  });
}
