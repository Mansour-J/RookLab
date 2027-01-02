import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/storage/new_id.dart';

/// Where the files of the books are. Tests replace it.
final documentFilesProvider = Provider<DocumentFiles>(
  (ref) => DocumentFiles(() async => '${(await getApplicationSupportDirectory()).path}/documents'),
);

/// The copies of the books that the user has added. Phones let an app see a file only when the user chooses it, and on
/// computers people move their files. Each has the name of its content, so the same book is never there twice.
class DocumentFiles {
  DocumentFiles(this._findFolder);

  final Future<String> Function() _findFolder;
  late final Future<String> _folder = _findFolder();

  static const _unfinished = '.part';

  /// Copies the file with this [content]. It can be larger than the memory. Null if it is no book with pages.
  Future<({String id, DocumentFormat format})?> take(Stream<List<int>> content) async {
    final folder = Directory(await _folder);
    await folder.create(recursive: true);
    final copy = File('${folder.path}/${newId()}$_unfinished');
    final start = BytesBuilder();
    DocumentFormat? format;
    final sink = copy.openWrite();
    late final Digest digest;
    try {
      digest = await sha256.bind(() async* {
        await for (final part in content) {
          if (format == null) {
            start.add(part);
            format = DocumentFormat.of(start.toBytes());
            if (format == null && start.length >= DocumentFormat.startLength) return;
          }
          sink.add(part);
          // Otherwise the whole file would wait in the memory for a slow disk.
          await sink.flush();
          yield part;
        }
      }()).first;
    } on Object {
      await _discard(sink, copy);
      rethrow;
    }
    final found = format;
    if (found == null) {
      await _discard(sink, copy);
      return null;
    }
    await sink.close();
    final id = '$digest';
    final file = File(await pathOf(id, found));
    // The same book is there already, and somebody may be reading it.
    await (file.existsSync() ? copy.delete() : copy.rename(file.path));
    return (id: id, format: found);
  }

  Future<void> _discard(IOSink sink, File copy) async {
    try {
      await sink.close();
    } on FileSystemException {
      // The disk was full, which the caller knows already.
    }
    if (copy.existsSync()) await copy.delete();
  }

  Future<String> pathOf(String id, DocumentFormat format) async =>
      '${await _folder}/$id.${format.name}';

  Future<File> _coverOf(String id) async => File('${await _folder}/$id.png');

  Future<void> saveCover(String id, Uint8List png) async =>
      (await _coverOf(id)).writeAsBytes(png, flush: true);

  /// The picture of the first page, if there is one.
  Future<Uint8List?> readCover(String id) async {
    final file = await _coverOf(id);
    return file.existsSync() ? file.readAsBytes() : null;
  }

  Future<void> remove(String id, DocumentFormat format) async {
    final file = File(await pathOf(id, format));
    if (file.existsSync()) await file.delete();
  }

  /// The identifiers of the books whose files are there.
  Future<Set<String>> findAll() async => {
    for (final file in await _list())
      if (_nameOf(file).split('.') case [final id, final end] when end != 'png') id,
  };

  /// Deletes the files of books that are not among [known], and what is left of a copy that was never finished.
  Future<void> removeOthers(Set<String> known) async {
    for (final file in await _list()) {
      if (!known.contains(_nameOf(file).split('.').first)) await file.delete();
    }
  }

  Future<List<File>> _list() async {
    final folder = Directory(await _folder);
    if (!folder.existsSync()) return const [];
    return folder.list().where((it) => it is File).cast<File>().toList();
  }

  static String _nameOf(File file) => file.uri.pathSegments.last;
}
