import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/maia/network.dart';

import '../support/chess.dart';

void main() {
  final bytes = File('assets/maia/maia3-5m.bin').readAsBytesSync();
  final maia = Maia(MaiaNetwork.read(ByteData.sublistView(bytes)));

  // Written by the original, with tool/maia_reference.py.
  final reference = jsonDecode(File('test/maia/reference.json').readAsStringSync()) as List;

  for (final {
        'fen': String fen,
        'moves': String moves,
        'rating': int rating,
        'chances': Map<String, dynamic> expected,
      }
      in reference.cast<Map<String, dynamic>>()) {
    test('expects the same as the original at $rating, after "$moves" from $fen', () {
      final game = gameFrom(fen, moves.split(' ').where((move) => move.isNotEmpty).toList());
      final chances = maia.chances([
        game.start.position,
        for (final node in game.moves) node.position,
      ], rating: rating);
      final position = game.position;
      expect(chances, hasLength(expected.length));
      for (final MapEntry(key: uci, value: chance) in expected.entries) {
        final found = chances.entries
            .where((it) => position.normalizeMove(it.key) == position.normalizeMove(move(uci)))
            .single;
        expect(found.value, closeTo(chance as num, 0.001), reason: uci);
      }
    });
  }

  test('a move is picked by its chance, but never one of the least likely', () {
    final chances = {
      const NormalMove(from: Square.e2, to: Square.e4): 0.6,
      const NormalMove(from: Square.d2, to: Square.d4): 0.36,
      const NormalMove(from: Square.g2, to: Square.g4): 0.04,
    };
    final random = Random(1);
    final counts = <String, int>{};
    for (var i = 0; i < 2000; i++) {
      counts.update(pickMove(chances, random).uci, (count) => count + 1, ifAbsent: () => 1);
    }
    expect(counts.keys, unorderedEquals(['e2e4', 'd2d4']));
    expect(counts['e2e4']! / 2000, closeTo(0.6 / 0.96, 0.04));
  });

  test('a file that is cut short is not taken for a network', () {
    expect(() => MaiaNetwork.read(ByteData.sublistView(bytes, 0, 1000000)), throwsFormatException);
  });
}
