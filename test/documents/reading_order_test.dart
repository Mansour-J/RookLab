import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Canvas, Offset, Rect, Size;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/reading_order.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/sheets/sheet_fonts.dart';
import 'package:rooklab/sheets/sheet_page.dart';
import 'package:rooklab/sheets/sheet_painter.dart';
import 'package:rooklab/storage/document_table.dart';

import '../support/sheets.dart';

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

/// Exercises with their captions, as many as the numbers in [rows] say.
_Page _grid(
  List<int> rows, {
  double size = 190,
  double down = 240,
  double crooked = 0,
  Set<int> missed = const {},
}) {
  final page = _Page(crooked: crooked);
  final across = size + 25;
  final left = (_width - across * rows.first + 25) / 2;
  var number = 0;
  for (final (row, count) in rows.indexed) {
    for (var column = 0; column < count; column++) {
      final (x, y) = (left + column * across, 60 + row * down);
      page.write(x, x + size * 0.7, top: y - 16, bottom: y - 6);
      // The paper has it, but the eyes have not seen it.
      missed.contains(number++)
          ? page.ink(Rect.fromLTWH(x, y, size, size))
          : page.board(x, y, size: size);
    }
  }
  return page;
}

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

  group('exercises in a grid are read row by row', () {
    List<int> upTo(int count) => [for (var i = 0; i < count; i++) i];

    test('also on a crooked page', () {
      for (final crooked in [0.0, 1.0, -1.0, 2.5, -2.5]) {
        expect(_grid([2, 2, 2], crooked: crooked).order, upTo(6), reason: '$crooked');
        final small = _grid([3, 3, 3, 3], size: 150, down: 200, crooked: crooked);
        expect(small.order, upTo(12), reason: '$crooked');
      }
    });

    test('also if the last row is not full', () {
      for (final crooked in [0.0, 1.5, -1.5]) {
        expect(_grid([2, 2, 1], crooked: crooked).order, upTo(5), reason: '$crooked');
        expect(_grid([2, 1], crooked: crooked).order, upTo(3), reason: '$crooked');
        for (final last in [1, 2]) {
          final small = _grid([3, 3, 3, last], size: 150, down: 200, crooked: crooked);
          expect(small.order, upTo(9 + last), reason: '$crooked');
        }
      }
    });

    test('also if the eyes have missed one', () {
      expect(_grid([2, 2, 2], missed: {2}).order, upTo(5));
      expect(_grid([3, 3, 3, 3], size: 150, down: 200, missed: {4}).order, upTo(11));
    });

    test('but not if the text is in columns, and its boards are at the same height', () {
      for (final crooked in [0.0, 1.0, -1.0]) {
        // Even if there are only a few more lines than below an exercise.
        for (final lines in [9, 14, 28]) {
          final page = _Page(crooked: crooked);
          for (final x in [60.0, 365.0]) {
            page.write(x, x + 275, top: 30, bottom: 90);
            for (var y = 100.0; y + 200 < _height - 30; y += 210 + lines * 14) {
              page
                ..board(x + 35, y)
                ..write(
                  x,
                  x + 275,
                  top: y + 205,
                  bottom: math.min(y + 207 + lines * 14, _height - 20),
                );
            }
          }
          expect(page._boards.length, greaterThanOrEqualTo(4));
          expect(page.order, upTo(page._boards.length), reason: '$lines lines, $crooked');
        }
        final narrow = _Page(crooked: crooked);
        for (final x in [30.0, 260.0, 490.0]) {
          for (final y in [60.0, 380.0, 700.0]) {
            narrow
              ..board(x + 10, y, size: 160)
              ..write(x, x + 180, top: y + 166, bottom: math.min(y + 310, _height - 20));
          }
        }
        expect(narrow.order, upTo(9), reason: '$crooked');
      }
    });
  });

  testWidgets('a sheet with exercises is read in the order of its numbers', (tester) async {
    await initializeDateFormatting();
    final fonts = (await tester.runAsync(SheetFonts.load))!;
    for (final perPage in SheetOptions.perPageChoices.where((it) => it > 2)) {
      for (final (hasLines, showsPlayers, title) in [
        (true, false, null),
        (false, true, null),
        (
          true,
          true,
          'White is to move, and wins a piece or gives mate in no more than three moves',
        ),
      ]) {
        // The last page is not full.
        final pages = layOut(
          [
            for (var i = 0; i < perPage * 2 - 1; i++)
              entryOf(i.isEven ? mateInOne : backRank, title: title),
          ],
          fonts,
          options: SheetOptions(
            perPage: perPage,
            hasLines: hasLines,
            showsPlayers: showsPlayers,
            hasSolutions: false,
            header: 'For Tuesday',
            footer: 'The chess club',
          ),
        );
        for (final page in pages) {
          final picture = await _draw(tester, page);
          final scale = picture.width / page.size.width;
          final boards = [
            for (final board in page.boards)
              if (board.rect.width > 50)
                FoundBoard(
                  corners: [
                    for (final corner in [
                      board.rect.topLeft,
                      board.rect.topRight,
                      board.rect.bottomRight,
                      board.rect.bottomLeft,
                    ])
                      corner * scale,
                  ],
                  squares: [
                    for (final _ in Square.values) (piece: null, certainty: 1, isMarked: false),
                  ],
                ),
          ];
          expect(
            inReadingOrder([...boards]..shuffle(math.Random(3)), picture),
            boards,
            reason: '$perPage on a page, lines: $hasLines, players: $showsPlayers',
          );
        }
      }
    }
  });

  for (final (name, page) in [
    ('height', _columns()),
    ('column', _grid([2, 2, 2])),
  ]) {
    test('a diagram that was numbered by its $name keeps its number, with what the user wrote', () {
      _keepsNumbers(page, isByColumn: name == 'column');
    });
  }
}

void _keepsNumbers(_Page page, {required bool isByColumn}) {
  final picture = Picture(width: _width, height: _height, pixels: page._pixels);
  NewDiagram seen(FoundBoard board) => diagramOf(board, picture);
  double place(FoundBoard board) =>
      isByColumn ? board.corners[0].dx * _height + board.corners[0].dy : board.corners[0].dy;
  final before = [...page._boards]..sort((a, b) => place(a).compareTo(place(b)));
  final earlier = [
    for (final (index, board) in before.indexed)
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
  expect(diagrams.keys.toSet(), {
    for (var number = 1; number <= before.length; number++)
      if (number != 2) number,
  }, reason: 'The second one was corrected');
  for (final MapEntry(key: number, value: diagram) in diagrams.entries) {
    expect(diagram.corners, seen(before[number - 1]).corners);
  }
}

/// A page of a sheet as a picture of it has it.
Future<Picture> _draw(WidgetTester tester, SheetPage page) async {
  const width = 1000;
  final height = (width * page.size.height / page.size.width).round();
  final recorder = ui.PictureRecorder();
  SheetPainter(page).paint(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
  final recording = recorder.endRecording();
  return (await tester.runAsync(() async {
    final image = await recording.toImage(width, height);
    final pixels = (await image.toByteData())!.buffer.asUint8List();
    image.dispose();
    return Picture(width: width, height: height, pixels: pixels);
  }))!;
}
