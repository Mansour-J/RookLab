import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/tablebases.dart';

import '../support/files.dart';

void main() {
  late Directory folder;

  setUp(() => folder = useTemporaryFolder());

  /// Every whole file has 16 bytes more than a multiple of 64.
  void write(String name, {int length = 80}) => File('${folder.path}/$name')
    ..createSync(recursive: true)
    ..writeAsBytesSync(Uint8List(length));

  Future<TablebaseProblem?> problem([Directory? place]) async =>
      switch (await Tablebases.find((place ?? folder).path)) {
        UnusableTablebases(:final problem) => problem,
        UsableTablebases() => null,
      };

  test('are found in a folder, and in those inside it', () async {
    write('KQvK.rtbw');
    write('KQvK.rtbz');
    write('KRPvKR.rtbw');
    write('readme.txt', length: 5);
    write('six pieces/KRPPvKR.rtbw', length: 144);
    write('six pieces/deeper/KQPPPvKR.rtbw');
    final found = await Tablebases.find(folder.path) as UsableTablebases;
    expect((found.count, found.pieces), (3, 6));
    // The program wants the folders in one line.
    final [first, second] = found.path.split(Platform.isWindows ? ';' : ':');
    expect(Directory(first).path, folder.path);
    expect(second, endsWith('six pieces'));
  });

  test('are missed if there are none, or only the half that does not say who wins', () async {
    expect(await problem(), TablebaseProblem.empty);
    write('KQvK.rtbz');
    write('KQvK.rtbw.part');
    write('notes.rtbw');
    expect(await problem(), TablebaseProblem.empty);
  });

  test('are missed if their folder is gone', () async {
    expect(await problem(Directory('${folder.path}/gone')), TablebaseProblem.gone);
  });

  test('are not given to the engine if a file is not whole, which would end it', () async {
    write('KQvK.rtbw');
    write('KRvK.rtbz', length: 5000);
    final found = await Tablebases.find(folder.path) as UnusableTablebases;
    expect((found.problem, found.file), (TablebaseProblem.damaged, 'KRvK.rtbz'));
  });

  test('need a folder with a name that can be told to the engine', () async {
    for (final name in ['two  spaces', if (Platform.isWindows) 'a;b' else 'a:b']) {
      write('$name/KQvK.rtbw');
      expect(await problem(Directory('${folder.path}/$name')), TablebaseProblem.name, reason: name);
    }
    write('Tabellen Jürgen Ω/KQvK.rtbw');
    expect(await problem(Directory('${folder.path}/Tabellen Jürgen Ω')), isNull);
  });
}
