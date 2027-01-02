// Guards the promise that RookLab credits everything it ships, and says what of it is not free.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chessboard/board_design.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/features/books/free_books.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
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

  test('everything that names the licence says that the name and the logo are not included', () {
    final notice = File('NOTICE.md').readAsStringSync();
    for (final section in ['7b', '7c', '7e']) {
      expect(notice, contains('(section $section)'));
    }
    for (final file in ['README.md', 'CONTRIBUTING.md', 'THIRD_PARTY_NOTICES.md']) {
      expect(File(file).readAsStringSync(), contains('(NOTICE.md)'), reason: file);
    }
    final pages = Directory('site')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.html'));
    expect(pages, isNotEmpty);
    for (final page in pages) {
      expect(page.readAsStringSync(), contains('/blob/main/NOTICE.md">'), reason: page.path);
    }
    expect(
      AppLocalizationsEn().aboutLicence,
      contains('The name and the logo of RookLab are not included'),
    );
  });

  test('every free book is documented, with its licence', () {
    for (final book in FreeBook.values) {
      expect(notices, contains('*${book.title}*'));
      if (book.licence case final licence?) expect(notices, contains(licence));
    }
  });

  test('Stockfish is credited, and the same version everywhere', () {
    const version = stockfishVersion;
    for (final (file, text) in [
      ('tool/stockfish/bundle_macos.sh', '\nversion=$version\n'),
      ('tool/stockfish/LICENSE.txt', 'Stockfish/tree/sf_$version\n'),
      ('THIRD_PARTY_NOTICES.md', '[Stockfish $version]('),
    ]) {
      expect(File(file).readAsStringSync(), contains(text), reason: file);
    }
  });

  test('the programs of the past are credited, with those who wrote them', () {
    for (final classic in Classic.values) {
      expect(notices, contains('| ${classic.title} |'));
      final source = File('lib/bots/${classic.name}.dart').readAsStringSync();
      expect(source, contains('copyright (c) 2021 Henning Rohde, under the MIT licence'));
    }
    final licence = File('tool/classics_reference/LICENSE.txt').readAsStringSync();
    expect(licence, contains('Permission is hereby granted, free of charge'));
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('    - tool/classics_reference/LICENSE.txt\n'),
    );
  });

  test('every piece set we ship is documented, credited in the app, and can be chosen', () {
    const package = 'third_party/chessground';
    final credits = File('$package/NOTICES').readAsStringSync();
    final sets = Directory('$package/assets/piece_sets').listSync().whereType<Directory>();
    final names = {
      for (final set in sets) set.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty),
    };
    expect(names, {for (final design in PieceDesign.inPackage) design.name});
    for (final name in names) {
      expect(notices, contains('| `$name` |'));
      expect(credits, contains('\n$name chess pieces\n'));
    }
  });

  test('all artwork from ShareChess can be chosen, is documented, and credited in the app', () {
    Set<String> filesIn(String folder) => {
      for (final file in Directory(folder).listSync())
        if (file.path.endsWith('.webp')) '$folder/${file.uri.pathSegments.last}',
    };
    final pieces = PieceDesign.values.skip(PieceDesign.inPackage.length);
    expect(filesIn('assets/pieces'), {
      for (final design in pieces)
        for (final asset in design.assets.values) asset.assetName,
    });
    expect(filesIn('assets/boards'), {
      for (final design in BoardDesign.values) ...design.squareImages.union(design.borderImages),
    });
    final credits = File('assets/pieces/LICENSE.txt').readAsStringSync();
    for (final name in {for (final design in pieces) design.name.split('_').first}) {
      expect(notices, contains('| `$name` |'));
      expect(credits, contains('$name chess pieces\n'));
    }
    expect(notices, contains('ShareChess'));
    expect(File('assets/boards/LICENSE.txt').readAsStringSync(), contains('CC BY-NC-SA 4.0'));
  });

  test('every set of sounds is complete, documented, and can be chosen', () {
    final sets = Directory('assets/sounds').listSync().whereType<Directory>();
    final names = {
      for (final set in sets) set.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty),
    };
    expect(names, {for (final set in SoundSet.values) set.name});
    final licence = File('assets/sounds/LICENSE.txt').readAsStringSync();
    for (final set in SoundSet.values) {
      expect(notices, contains('`${set.name}`'));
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

  test('the licences of PDFium and of what is in it are in the app', () async {
    // A new version of the package can bring another PDFium: then put the texts of its release in this file.
    expect(
      File('pubspec.lock').readAsStringSync(),
      matches(r'  pdfium_dart:\n(    .*\n)*    version: "0\.4\.3"\n'),
    );
    expect(notices, contains('/releases/tag/chromium%2F8125)'));
    final texts = File('tool/pdfium/LICENSE.txt').readAsStringSync().split('\n${'-' * 80}\n');
    final names = {
      for (final text in texts) text.split('\n').first.replaceFirst(', in PDFium', ''),
    };
    expect(names, containsAll(['PDFium', 'pdfium-binaries', 'FreeType', 'ICU', 'Abseil', 'zlib']));
    final packed = await rootBundle.load('NOTICES.Z');
    final inApp = utf8.decode(gzip.decode(Uint8List.sublistView(packed)));
    for (final text in texts) {
      expect(inApp, contains(text.trimRight()), reason: text.split('\n').first);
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
