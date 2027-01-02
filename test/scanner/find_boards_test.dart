import 'dart:io';
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/picture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  test('finds the board in a picture of the website, and reads it', () async {
    final picture = await Picture.read(File('site/img/board-0-412.webp').readAsBytesSync());
    final [board] = await container.read(findBoardsProvider)(picture!);
    expect(board.board.fen, '4kb1r/p2r1ppp/4qn2/1B2p1B1/4P3/1Q6/PPP2PPP/2KR4');
    expect(board.bottom, Side.white);
    for (final (index, (x, y)) in [(16, 16), (396, 16), (396, 396), (16, 396)].indexed) {
      expect(board.corners[index].dx, closeTo(x, 4));
      expect(board.corners[index].dy, closeTo(y, 4));
    }
  });

  test('finds nothing where nothing is', () async {
    final empty = Picture(width: 300, height: 200, pixels: Uint8List(300 * 200 * 4));
    expect(await container.read(findBoardsProvider)(empty), isEmpty);
  });
}
