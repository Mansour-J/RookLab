import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/reading_order.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/storage/document_table.dart';

const _width = 700, _height = 1000;

/// A page with boards and text, which can be [crooked] by so many degrees.
final class _Page {
  _Page({this.crooked = 0, this.paper = 255});

  final double crooked;
  final int paper;
  late final _pixels = Uint8List(_width * _height * 4)..fillRange(0, _width * _height * 4, paper);
  final _boards = <FoundBoard>[];

  Offset _turn(double x, double y) {
    final angle = crooked * math.pi / 180;
    final fromMiddle = Offset(x - _width / 2, y - _height / 2);
    return Offset(
      _width / 2 + fromMiddle.dx * math.cos(angle) - fromMiddle.dy * math.sin(angle),
      _height / 2 + fromMiddle.dx * math.sin(angle) + fromMiddle.dy * math.cos(angle),
    );
  }

  void ink(Rect area) {
    for (var y = area.top; y < area.bottom; y++) {
      for (var x = area.left; x < area.right; x++) {
        final at = _turn(x, y);
        final i = (at.dy.floor() * _width + at.dx.floor()) * 4;
        _pixels.fillRange(i, i + 3, paper ~/ 8);
      }
    }
  }

  /// Lines of words, from [left] to [right] and from [top] to [bottom].
  void write(double left, double right, {required double top, required double bottom}) {
    final random = math.Random(top.toInt());
    for (var y = top; y + 8 <= bottom; y += 14) {
      for (var x = left; x < right;) {
        final word = 12.0 + random.nextInt(40);
        ink(Rect.fromLTRB(x, y, math.min(x + word, right), y + 7));
        x += word + 5;
      }
    }
  }

  /// A board with nothing but a king, whose square says which one it is.
  void board(double x, double y, {double size = 200}) {
    ink(Rect.fromLTWH(x, y, size, size));
    final king = _boards.length;
    _boards.add(
      FoundBoard(
        corners: [
          for (final (dx, dy) in [(0, 0), (1, 0), (1, 1), (0, 1)])
            _turn(x + dx * size, y + dy * size),
        ],
        squares: [
          for (final square in Square.values)
            (piece: square == king ? Piece.whiteKing : null, certainty: 1, isMarked: false),
        ],
      ),
    );
  }

  /// The boards as they are read, by the order in which the test has put them there. The eyes find them by their height.
  List<int> get order {
    final found = [..._boards]..sort((a, b) => a.corners[0].dy.compareTo(b.corners[0].dy));
    final picture = Picture(width: _width, height: _height, pixels: _pixels);
    return [for (final it in inReadingOrder(found, picture)) it.board.kingOf(Side.white)!];
  }
}

/// Two columns of text, each with two boards that are not as high as those beside them.
_Page _columns({double crooked = 0, int paper = 255}) => _Page(crooked: crooked, paper: paper)
  ..write(60, 335, top: 50, bottom: 110)
  ..board(95, 125)
  ..write(60, 335, top: 340, bottom: 600)
  ..board(95, 615)
  ..write(60, 335, top: 830, bottom: 930)
  ..write(365, 640, top: 50, bottom: 105)
  ..board(400, 118)
  ..write(365, 640, top: 330, bottom: 500)
  ..board(400, 515)
  ..write(365, 640, top: 730, bottom: 930);

void main() {
  group('boards are read', () {
    test('column by column', () {
      expect(_columns().order, [0, 1, 2, 3]);
      expect(_columns(crooked: 0.8).order, [0, 1, 2, 3]);
      expect(_columns(crooked: -0.8).order, [0, 1, 2, 3]);
    });

    test('also from a dark photo, and with dust or a line between the columns', () {
      expect(_columns(paper: 90).order, [0, 1, 2, 3]);
      final page = _columns()
        ..ink(const Rect.fromLTWH(349, 40, 1, 900))
        ..ink(const Rect.fromLTWH(341, 420, 2, 1))
        ..ink(const Rect.fromLTWH(354, 560, 2, 1));
      expect(page.order, [0, 1, 2, 3]);
    });

    test('in each part of a page that a wide board or a title divides', () {
      final wide = _Page()
        ..board(95, 60)
        ..board(400, 50)
        ..board(150, 300, size: 400)
        ..board(95, 730)
        ..board(400, 720);
      expect(wide.order, [0, 1, 2, 3, 4]);
      final titled = _Page()
        ..board(95, 60)
        ..write(60, 335, top: 280, bottom: 440)
        ..board(400, 50)
        ..write(365, 640, top: 280, bottom: 440)
        ..ink(const Rect.fromLTWH(200, 460, 300, 20))
        ..board(95, 520)
        ..write(60, 335, top: 740, bottom: 940)
        ..board(400, 510)
        ..write(365, 640, top: 740, bottom: 940);
      expect(titled.order, [0, 1, 2, 3]);
    });

    test('by their height if there is only one column', () {
      final below = _Page()
        ..board(250, 60)
        ..write(60, 640, top: 280, bottom: 480)
        ..board(240, 500)
        ..write(60, 640, top: 720, bottom: 940);
      expect(below.order, [0, 1]);
      // The text goes around them.
      final beside = _Page()
        ..board(60, 60)
        ..write(280, 640, top: 60, bottom: 260)
        ..write(60, 640, top: 270, bottom: 340)
        ..board(440, 350)
        ..write(60, 420, top: 350, bottom: 550)
        ..write(60, 640, top: 560, bottom: 640)
        ..board(60, 650)
        ..write(280, 640, top: 650, bottom: 850);
      expect(beside.order, [0, 1, 2]);
      final pairs = _Page()
        ..board(100, 70)
        ..board(400, 60)
        ..write(60, 640, top: 290, bottom: 480)
        ..board(100, 510)
        ..board(400, 500)
        ..write(60, 640, top: 730, bottom: 940);
      expect(pairs.order, [0, 1, 2, 3]);
    });

    test('from the left to the right if they are beside each other', () {
      final page = _Page()
        ..board(40, 62, size: 190)
        ..board(255, 60, size: 190)
        ..board(470, 58, size: 190);
      expect(page.order, [0, 1, 2]);
      expect((_Page()..board(40, 62)).order, [0]);
      expect(_Page().order, isEmpty);
    });
  });

  test('a diagram that was numbered by its height keeps its number, with what the user wrote', () {
    final page = _columns();
    final picture = Picture(width: _width, height: _height, pixels: page._pixels);
    NewDiagram seen(FoundBoard board) => diagramOf(board, picture);
    final byHeight = [...page._boards]..sort((a, b) => a.corners[0].dy.compareTo(b.corners[0].dy));
    final earlier = [
      for (final (index, board) in byHeight.indexed)
        Diagram((
          place: (document: 'a', page: 1, number: index + 1),
          corners: seen(board).corners,
          fen: seen(board).fen,
          certainty: 1,
          isCorrected: index == 1,
          note: index == 2 ? 'White wins' : null,
        )),
    ];
    final (:diagrams, :removed) = updateDiagrams(earlier, [
      for (final board in inReadingOrder(page._boards, picture)) seen(board),
    ]);
    expect(removed, isEmpty);
    expect(diagrams.keys.toSet(), {1, 3, 4}, reason: 'The second one was corrected');
    for (final MapEntry(key: number, value: diagram) in diagrams.entries) {
      expect(diagram.corners, seen(byHeight[number - 1]).corners);
    }
  });
}
