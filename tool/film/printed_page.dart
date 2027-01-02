import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:rooklab/design/theme.dart';

import '../../test/support/documents.dart';
import '../../test/support/printed_boards.dart';

/// The book in the pictures of the website. Nobody else has written it, so nobody else has a say in where it is shown.
const _title = 'Rook endings, step by step';

/// The position of Lucena, and that of Philidor.
const _boards = ['3K4/3P2k1/8/8/8/8/2r5/5R2 w - - 0 1', '4k3/R7/1r6/3KP3/8/8/8/8 b - - 0 1'];

const _words = [
  [
    'White has to win this, and knows how: with a bridge. The rook goes to the',
    'fourth rank first. Then the king can leave the pawn, and when the checks',
    'come from behind, the rook steps in between.',
  ],
  [
    'Here it is Black who needs to know something. The rook stays on the sixth',
    'rank until the pawn goes there. Then it runs to the far end of the board,',
    'and the white king has nowhere to hide from its checks.',
  ],
];

const _size = Size(480, 720);
const _side = 204.0;
const _left = 138.0;

double _top(int index) => 84 + index * 310;

/// The book as a PDF file, with a page for each of a few chapters.
Future<Uint8List> makeBook() async {
  final boards = <PdfPicture>[
    for (final (index, fen) in _boards.indexed)
      (
        area: Rect.fromLTWH(_left, _top(index) + 72, _side, _side),
        width: 960,
        height: 960,
        pixels: await rgbOf(await drawPrintedBoard(fen, side: 960)),
      ),
  ];
  const chapters = ['The bridge', 'The sixth rank', 'The long side', 'Cut off', 'Two pawns'];
  return makePdf(
    [
      for (final (number, chapter) in chapters.indexed)
        pdfPage(
          size: _size,
          lines: [
            (x: 48, y: 52, size: 19, text: '${number + 1}. $chapter'),
            for (final (index, lines) in _words.indexed)
              for (final (row, line) in lines.indexed)
                (x: 48, y: _top(index) + row * 18, size: 11.5, text: line),
          ],
          pictures: boards,
        ),
    ],
    title: _title,
    chapters: [for (final (number, chapter) in chapters.indexed) (chapter, number + 1)],
  );
}

/// A photo of a page with a diagram, as somebody takes it who holds a phone over a book.
Future<Uint8List> takePhoto() async {
  const size = Size(1200, 1300);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(const Color(0xFF5B4636), BlendMode.src);
  canvas
    ..transform(
      (Matrix4.identity()
            ..setEntry(3, 2, 0.0006)
            ..translateByDouble(150, 90, 0, 1)
            ..rotateX(-0.28)
            ..rotateY(0.16)
            ..rotateZ(0.05)
            ..scaleByDouble(2, 2, 1, 1))
          .storage,
    )
    ..drawRect(
      const Rect.fromLTWH(6, 8, 480, 560),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    )
    ..drawRect(const Rect.fromLTWH(0, 0, 480, 560), Paint()..color = const Color(0xFFF4F0E6));
  void write(double y, double size, String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          fontSize: size,
          color: const Color(0xFF26221E),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter
      ..paint(canvas, Offset(44, y))
      ..dispose();
  }

  write(36, 19, '1. The bridge');
  for (final (row, line) in _words[0].indexed) {
    write(76 + row * 18, 11, line);
  }
  final board = await drawPrintedBoard(_boards[0], side: 960);
  const area = Rect.fromLTWH(110, 150, 260, 260);
  canvas
    ..drawImageRect(
      board,
      const Rect.fromLTWH(0, 0, 960, 960),
      area,
      Paint()..filterQuality = FilterQuality.high,
    )
    ..drawRect(
      area,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF26221E),
    );
  for (final (row, line) in _words[1].indexed) {
    write(440 + row * 18, 11, line);
  }
  final recording = recorder.endRecording();
  final image = await recording.toImage(size.width.round(), size.height.round());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return png!.buffer.asUint8List();
}
