// Guards the promise that RookLab ships only free software and artwork, and credits all of it.
import 'dart:io';

import 'package:chessground/chessground.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/board_style.dart';

void main() {
  final notices = File('THIRD_PARTY_NOTICES.md').readAsStringSync();

  test('every direct dependency is documented', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final dependencies = pubspec.split('\ndependencies:\n')[1].split('\ndev_dependencies:\n').first;
    final names = RegExp(
      r'^  (\w+):',
      multiLine: true,
    ).allMatches(dependencies).map((match) => match[1]!);
    expect(names, contains('dartchess'));
    for (final name in names) {
      expect(notices, contains('`$name`'));
    }
  });

  test('every piece set we ship is documented, and credited in the app', () {
    const package = 'third_party/chessground';
    final credits = File('$package/NOTICES').readAsStringSync();
    final sets = Directory('$package/assets/piece_sets').listSync().whereType<Directory>();
    expect(sets, isNotEmpty);
    for (final set in sets) {
      final name = set.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty);
      expect(notices, contains('`$name`'));
      expect(credits, contains('$name chess pieces'));
    }
  });

  test('no other artwork is left in the board package', () {
    final others = Directory('third_party/chessground/assets').listSync();
    expect(others.map((entry) => entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty)), [
      'piece_sets',
    ]);
  });

  test('the pieces that the board uses are there', () async {
    for (final asset in BoardStyle.pieces.values) {
      await expectLater(rootBundle.load(asset.keyName), completes, reason: asset.keyName);
    }
    expect(ChessgroundImages.instance.isAllLoaded(BoardStyle.pieces), isTrue);
  });
}
