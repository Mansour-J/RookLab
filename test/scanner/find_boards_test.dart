import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';

/// What `tool/scanner/fixtures.py` has drawn, with pieces and boards that the eyes did not learn from.
final _facts =
    (jsonDecode(File('test/scanner/pictures/boards.json').readAsStringSync())
            as Map<String, Object?>)
        .map((name, boards) => MapEntry(name, (boards! as List).cast<Map<String, Object?>>()));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  setUpAll(() => container = ProviderContainer());
  tearDownAll(() => container.dispose());

  Future<List<FoundBoard>> look(String path) async {
    final picture = await Picture.read(File(path).readAsBytesSync());
    return container.read(findBoardsProvider)(picture!);
  }

  for (final (name, what) in const [
    ('website', 'on a website'),
    ('phone', 'in an app on a phone'),
    ('page', 'on the page of a book'),
    ('scan', 'on a page that was scanned badly'),
    ('photo', 'on a page that was photographed at an angle'),
    ('sideways', 'on a page that lies on its side'),
  ]) {
    test('finds and reads every board $what', () async {
      final found = await look('test/scanner/pictures/$name.webp');
      final expected = _facts[name]!;
      expect(found.map((it) => it.board.fen), expected.map((it) => it['board']));
      expect(found.map((it) => it.bottom.name), expected.map((it) => it['bottom']));
      for (final (index, board) in found.indexed) {
        final marked = [
          for (final square in Square.values)
            if (board.squares[square].isMarked) square.name,
        ]..sort();
        expect(marked, expected[index]['marked']);
        final side = (board.corners[1] - board.corners[0]).distance / 8;
        for (final (i, corner)
            in (expected[index]['corners']! as List).cast<List<Object?>>().indexed) {
          final [x as num, y as num] = corner;
          final off = (board.corners[i] - Offset(x.toDouble(), y.toDouble())).distance;
          expect(off, lessThan(side / 3), reason: 'corner $i of board $index');
        }
      }
    });
  }

  test('finds the board in a picture of our website', () async {
    final [board] = await look('site/img/board-0-412.webp');
    expect(board.board.fen, '4kb1r/p2r1ppp/4qn2/1B2p1B1/4P3/1Q6/PPP2PPP/2KR4');
    expect(board.bottom, Side.white);
    expect(board.certainty, greaterThan(0.9));
  });

  // The first network sees a smaller board there that is not turned, so this needs another try.
  test('finds a board that nearly stands on its corner', () async {
    final straight = await Picture.read(File('site/img/board-0-412.webp').readAsBytesSync());
    final Picture(:width, :height, :pixels) = straight!;
    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    final codec = await ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    ).instantiateCodec();
    final image = (await codec.getNextFrame()).image;
    final recorder = ui.PictureRecorder();
    final side = (width + height) * 1.2;
    ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xffe8e8e8), ui.BlendMode.src)
      ..translate(side / 2, side / 2)
      ..rotate(44 * math.pi / 180)
      ..drawImage(
        image,
        Offset(-width / 2, -height / 2),
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    final turned = await recorder.endRecording().toImage(side.ceil(), side.ceil());
    final bytes = await turned.toByteData();
    final picture = Picture(
      width: turned.width,
      height: turned.height,
      pixels: bytes!.buffer.asUint8List(),
    );

    final [board] = await container.read(findBoardsProvider)(picture);
    expect(board.board.fen, '4kb1r/p2r1ppp/4qn2/1B2p1B1/4P3/1Q6/PPP2PPP/2KR4');
    expect((board.corners[1] - board.corners[0]).direction * 180 / math.pi, closeTo(44, 1));
  });

  test('finds nothing where nothing is', () async {
    expect(await look('test/scanner/pictures/nothing.webp'), isEmpty);
    final empty = Picture(width: 300, height: 200, pixels: Uint8List(300 * 200 * 4));
    expect(await container.read(findBoardsProvider)(empty), isEmpty);
    final dot = Picture(width: 1, height: 1, pixels: Uint8List(4));
    expect(await container.read(findBoardsProvider)(dot), isEmpty);
  });

  test('looks at one picture after the other, and answers even if nobody needs more', () async {
    final other = ProviderContainer();
    final empty = Picture(width: 64, height: 64, pixels: Uint8List(64 * 64 * 4));
    final answers = [for (var i = 0; i < 3; i++) other.read(findBoardsProvider)(empty)];
    other.dispose();
    expect(await Future.wait(answers), everyElement(isEmpty));
  });

  group('An error comes back to whoever asked, and the next picture is looked at as usual', () {
    final empty = Picture(width: 64, height: 64, pixels: Uint8List(64 * 64 * 4));
    Matcher failsWith(String what) =>
        throwsA(isA<Error>().having((it) => '$it', 'what it says', contains(what)));

    test('if something goes wrong with one picture', () async {
      final look = container.read(findBoardsProvider);
      // No picture has a size like this.
      final impossible = Picture(width: -1, height: -1, pixels: Uint8List(4));
      final answers = [look(empty), look(impossible), look(empty)];
      expect(await answers.first, isEmpty);
      await expectLater(answers[1], failsWith('Invalid argument'));
      expect(await answers.last, isEmpty);
    });

    test('if the file is damaged', () async {
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
      final other = ProviderContainer();
      addTearDown(other.dispose);
      final look = other.read(findBoardsProvider);
      messenger.setMockMessageHandler('flutter/assets', (_) async => ByteData(1000));
      final answers = [look(empty), look(empty)];
      for (final answer in answers) {
        await expectLater(answer, failsWith('The eyes are not complete'));
      }
      messenger.setMockMessageHandler('flutter/assets', (_) async => null);
      await expectLater(look(empty), failsWith('Unable to load asset'));
      final file = File('assets/scanner/eyes.bin').readAsBytesSync();
      messenger.setMockMessageHandler('flutter/assets', (_) async => ByteData.sublistView(file));
      expect(await look(empty), isEmpty);
    });

    test('if the eyes have closed', () async {
      final other = ProviderContainer();
      final look = other.read(findBoardsProvider);
      expect(await look(empty), isEmpty);
      other.dispose();
      // This one gets there when they do not listen any more.
      await expectLater(look(empty), failsWith('The eyes have closed'));
      expect(await look(empty), isEmpty);
    });
  });
}
