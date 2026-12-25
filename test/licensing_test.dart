// Guards the promise that RookLab ships only free software and artwork, and credits all of it.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/signals/signals.dart';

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

  test('Stockfish is credited, and the same version everywhere', () {
    final version = RegExp(r'STOCKFISH_VERSION "(\d+)"')
        .firstMatch(File('tool/stockfish/stockfish.cmake').readAsStringSync())![1]!;
    for (final (file, text) in [
      ('tool/stockfish/bundle_macos.sh', '\nversion=$version\n'),
      ('tool/stockfish/LICENSE.txt', 'Stockfish/tree/sf_$version\n'),
      ('THIRD_PARTY_NOTICES.md', '[Stockfish $version]('),
    ]) {
      expect(File(file).readAsStringSync(), contains(text), reason: file);
    }
  });

  test('every piece set we ship is documented, credited in the app, and can be chosen', () {
    const package = 'third_party/chessground';
    final credits = File('$package/NOTICES').readAsStringSync();
    final sets = Directory('$package/assets/piece_sets').listSync().whereType<Directory>();
    final names = {
      for (final set in sets) set.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty),
    };
    expect(names, {for (final design in PieceDesign.values) design.name});
    for (final name in names) {
      expect(notices, contains('| `$name` |'));
      expect(credits, contains('\n$name chess pieces\n'));
    }
  });

  test('every set of sounds is complete, free, documented, and can be chosen', () {
    final sets = Directory('assets/sounds').listSync().whereType<Directory>();
    final names = {
      for (final set in sets) set.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty),
    };
    // The set that Lichess itself uses is not free, so it cannot be here.
    expect(names, {for (final set in SoundSet.values) set.name});
    final licence = File('assets/sounds/LICENSE.txt').readAsStringSync();
    for (final set in SoundSet.values) {
      expect(notices, contains('| `${set.name}` |'));
      expect(licence, contains('"${set.name}"'));
      for (final sound in Sound.values) {
        // Some sounds of Lichess are only a reference to another one.
        expect(File(set.assetOf(sound)).lengthSync(), greaterThan(1000));
      }
    }
  });

  test('licences that have to be passed on in full are', () {
    final credits = File('third_party/chessground/NOTICES').readAsStringSync();
    for (final licence in Directory('tool/licences').listSync().whereType<File>()) {
      expect(credits, contains(licence.readAsStringSync().trimRight()), reason: licence.path);
    }
  });

  test('no other artwork is left in the board package', () {
    final others = Directory('third_party/chessground/assets').listSync();
    expect(others.map((entry) => entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty)), [
      'piece_sets',
    ]);
  });

  test('all pieces that can be chosen are there', () async {
    for (final design in PieceDesign.values) {
      expect(design.assets, hasLength(12));
      for (final asset in design.assets.values) {
        await expectLater(rootBundle.load(asset.keyName), completes, reason: asset.keyName);
      }
    }
  });
}
