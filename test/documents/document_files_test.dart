import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/document_files.dart';

/// A file that arrives in pieces of this [size].
Stream<List<int>> _inPieces(Uint8List bytes, int size) async* {
  for (var at = 0; at < bytes.length; at += size) {
    yield bytes.sublist(at, at + size > bytes.length ? bytes.length : at + size);
  }
}

void main() {
  late Directory folder;
  late DocumentFiles files;

  /// What is in the folder, with the names of the books made short.
  List<String> names() => [
    for (final file in folder.listSync(recursive: true).whereType<File>())
      file.uri.pathSegments.last,
  ]..sort();

  setUp(() {
    folder = Directory.systemTemp.createTempSync('rooklab_test_');
    addTearDown(() => folder.deleteSync(recursive: true));
    files = DocumentFiles(() async => '${folder.path}/documents');
  });

  final pdf = Uint8List.fromList([
    ...'%PDF-1.7\n'.codeUnits,
    for (var i = 0; i < 5000; i++) i & 0xFF,
  ]);

  test('copies a book once, and calls it after what is in it', () async {
    expect(await files.findAll(), isEmpty);
    final id = '${sha256.convert(pdf)}';
    expect(await files.take(_inPieces(pdf, 3)), (id: id, format: DocumentFormat.pdf));
    expect(names(), ['$id.pdf']);
    expect(File(await files.pathOf(id, DocumentFormat.pdf)).readAsBytesSync(), pdf);
    expect(await files.take(_inPieces(pdf, 4096)), (id: id, format: DocumentFormat.pdf));
    expect(names(), ['$id.pdf']);
    expect(await files.findAll(), {id});
  });

  test('leaves nothing of a file that is no book, or that ends in an error', () async {
    for (final length in [10, 1024, 50000]) {
      expect(await files.take(_inPieces(Uint8List(length), 700)), isNull);
      expect(names(), isEmpty);
    }
    expect(await files.take(const Stream.empty()), isNull);
    Stream<List<int>> broken() async* {
      yield pdf;
      throw const FileSystemException('The card was taken out');
    }

    await expectLater(files.take(broken()), throwsA(isA<FileSystemException>()));
    expect(names(), isEmpty);
  });

  test('has a picture for a book, and removes what nobody needs', () async {
    final (:id, :format) = (await files.take(_inPieces(pdf, 4096)))!;
    expect(await files.readCover(id), isNull);
    await files.saveCover(id, Uint8List.fromList([1, 2, 3]));
    expect(await files.readCover(id), [1, 2, 3]);
    final other = (await files.take(Stream.value('AT&TFORM'.codeUnits)))!;
    expect(other.format, DocumentFormat.djvu);
    // RookLab was closed while it copied another one.
    File('${folder.path}/documents/half.part').writeAsBytesSync([1]);

    await files.removeOthers({id});
    expect(names(), ['$id.pdf', '$id.png']);
    await files.remove(id, format);
    await files.remove(id, format);
    expect(names(), ['$id.png']);
    expect(await files.findAll(), isEmpty, reason: 'a picture is no book');
  });
}
