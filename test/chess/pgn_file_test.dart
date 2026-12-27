import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chess/pgn_file.dart';

List<PgnPart> _split(String text) => splitPgn(text).toList();

String _movesOf(GameReading reading) =>
    reading.game.toEnd().moves.map((move) => move.san).join(' ');

void main() {
  group('decodePgn', () {
    test('reads the encodings that books come in', () {
      const text = '{Größe – “naïve”}';
      Uint8List bytes(List<int> list) => Uint8List.fromList(list);
      expect(decodePgn(bytes(utf8.encode(text))), text);
      expect(decodePgn(bytes([0xEF, 0xBB, 0xBF, ...utf8.encode(text)])), text);
      expect(
        decodePgn(
          bytes([
            0xFF,
            0xFE,
            for (final unit in text.codeUnits) ...[unit & 255, unit >> 8],
          ]),
        ),
        text,
      );
      expect(
        decodePgn(
          bytes([
            0xFE,
            0xFF,
            for (final unit in text.codeUnits) ...[unit >> 8, unit & 255],
          ]),
        ),
        text,
      );
      // Windows-1252, and Windows-1251.
      expect(
        decodePgn(
          bytes([...'Gr'.codeUnits, 0xF6, 0xDF, ...'e '.codeUnits, 0x96, 0x20, 0x93, 0x94]),
        ),
        'Größe – “”',
      );
      expect(
        decodePgn(bytes([0xCF, 0xE5, 0xF8, 0xEA, 0xE0, 0x20, 0xB9, 0x20, ...'e4'.codeUnits])),
        'Пешка № e4',
      );
    });

    test('a few wrong bytes do not spoil the rest', () {
      final bytes = [...utf8.encode('Größe für Übung'), 0xF6, ...utf8.encode(' ä')];
      expect(decodePgn(Uint8List.fromList(bytes)), 'Größe für Übung\uFFFD ä');
    });
  });

  group('splitPgn', () {
    test('finds every game, also without tags, moves or empty lines', () {
      final parts = _split(
        '1. e4 e5 *\n[Event "Two"]\n[White "A"]\n1. d4 *\r\n\r\n[Event "Only a chapter"]\r\n'
        '[Event "Three"] [White "B"]\r\n\r\n{Text}\r\n1. c4 *',
      );
      expect(parts.map((part) => part.tags['Event']), [null, 'Two', 'Only a chapter', 'Three']);
      expect(parts.last.tags['White'], 'B');
      expect(parts.map((part) => _movesOf(readBookGame(part.pgn))), ['e4 e5', 'd4', '', 'c4']);
    });

    test('has nothing in an empty file', () {
      expect(_split(''), isEmpty);
      expect(_split(' \n\r\n'), isEmpty);
    });

    test('brackets in a comment are no tags', () {
      final parts = _split(
        '[Event "One"]\n\n1. e4 {See\n[White "nobody"] and\n[%csl Ge4] more} e5 *',
      );
      expect(parts, hasLength(1));
      expect(_movesOf(readBookGame(parts.single.pgn)), 'e4 e5');
    });

    test('a comment without an end does not swallow the next game', () {
      final parts = _split('[Event "One"]\n\n1. e4 {Oh dear\n\n[Event "Two"]\n\n1. d4 d5 *\n');
      expect(parts.map((part) => part.tags['Event']), ['One', 'Two']);
      expect(readBookGame(parts.first.pgn).game.toEnd().current.note, 'Oh dear');
      expect(_movesOf(readBookGame(parts.last.pgn)), 'd4 d5');
    });

    test('takes tags with quotation marks and backslashes in them', () {
      final parts = _split(
        '[Event "The "Immortal" game"]\n[White "C:\\books"]\n[Black "Say \\"x\\""]\n\n1. e4 *',
      );
      final game = readBookGame(parts.single.pgn).game;
      expect(game.tags['Event'], 'The "Immortal" game');
      expect(game.tags['White'], r'C:\books');
      expect(game.tags['Black'], 'Say "x"');
    });

    test('damaged files never make it fail, and it is fast enough for large ones', () {
      const good =
          '[Event "A"]\n[Result "1-0"]\n\n1. e4 {[%csl Ge4] a} e5 (1... c5 2. Nf3) 2. -- \$1 Nf6 1-0\n\n';
      final random = math.Random(7);
      const noise = '{}()[]"\\;%\n\r\$0 1.eN-*';
      for (var round = 0; round < 300; round++) {
        final text = (good * 3).split('');
        for (var i = 0; i < 12; i++) {
          text[random.nextInt(text.length)] = noise[random.nextInt(noise.length)];
        }
        for (final part in splitPgn(text.join())) {
          try {
            writePgn(readBookGame(part.pgn).game);
          } on GameTextException {
            // A reason is as good as a game.
          }
        }
      }
      expect(splitPgn(good * 20000).length, 20000);
    });
  });

  group('readBookGame', () {
    test('lets a side pass', () {
      final reading = readBookGame('1. e4 e5 2. Nf3 (2. -- Nc6 3. Bc4) Nc6 3. Z0 Nf6 4. d4 *');
      expect(reading.firstIllegalMove, isNull);
      expect(reading.shortenedVariations, 0);
      expect(_movesOf(reading), 'e4 e5 Nf3 Nc6 -- Nf6 d4');
      final passed = reading.game.toEnd().moves[4];
      expect(passed.isNullMove, isTrue);
      expect(passed.number, 3);
      expect(reading.game.toEnd().moves.last.number, 4);
      expect(_movesOf(readBookGame(writePgn(reading.game))), _movesOf(reading));
      // Nowhere else.
      expect(readGame('1. e4 -- 2. d4 *').firstIllegalMove, isNotNull);
    });

    test('but not in check', () {
      expect(_movesOf(readBookGame('1. e4 f5 2. Qh5+ -- *')), 'e4 f5 Qh5+');
    });

    test('knows the pieces in other languages', () {
      for (final (text, moves) in [
        ('1. e4 e5 2. Sf3 Sc6 3. Lb5 (3. Lc4) a6 4. 0-0 {Der Sf3} *', 'e4 e5 Nf3 Nc6 Bb5 a6 O-O'),
        ('1. e4 d5 2. exd5 Dxd5 3. Cc3 Dd8 4. Df3 *', 'e4 d5 exd5 Qxd5 Nc3 Qd8 Qf3'),
        ('1. e4 e5 2. Re2 Cc6 3. Cf3 Ac5 *', 'e4 e5 Ke2 Nc6 Nf3 Bc5'),
      ]) {
        expect(_movesOf(readBookGame(text)), moves);
      }
      final promoted = readBookGame('[FEN "8/P6k/8/8/8/8/8/K7 w - - 0 1"]\n\n1. a8=D Kg7 2. Tb7 *');
      expect(_movesOf(promoted), startsWith('a8=Q'));
      expect(() => readBookGame('1. e4 e5 2. Xf3'), throwsA(isA<UnknownNotation>()));
    });

    test('a chapter can be only text', () {
      final game = readBookGame('[White "Introduction"]\n\n{Welcome.} *').game;
      expect(game.start.note, 'Welcome.');
      expect(game.isAtEnd, isTrue);
    });
  });
}
