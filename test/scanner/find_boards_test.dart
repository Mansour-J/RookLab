import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
}
