import 'dart:async';
import 'dart:convert' show ChunkedConversionSink;
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/online/online_game.dart' show OnlineException, OnlineProblem;
import 'package:rooklab/online/web.dart';

/// Why something could not be downloaded.
enum DownloadProblem {
  notConnected,
  siteFailed,

  /// It arrived, but is not what it should be.
  wrongFile,

  /// It could not be written, most likely because there is no room.
  notSaved,
}

class DownloadException implements Exception {
  const DownloadException(this.problem);

  final DownloadProblem problem;

  @override
  String toString() => 'DownloadException: ${problem.name}';
}

/// Keeps what was downloaded in a folder. Tests replace it.
class DownloadStore {
  DownloadStore(this._folder, {FetchFile? fetch, DownloadSource? Function(Download)? sourceOf})
    : _fetch = fetch ?? fetchFile,
      _sourceOf = sourceOf ?? ((download) => _source(download));

  static Future<DownloadStore> open() async {
    final support = await getApplicationSupportDirectory();
    final store = DownloadStore(Directory('${support.path}/downloads'));
    await store._removeLeftovers();
    return store;
  }

  static DownloadSource? _source(Download download) => sourceOf(download, Abi.current());

  final Directory _folder;
  final FetchFile _fetch;
  final DownloadSource? Function(Download) _sourceOf;

  Directory _folderOf(Download download) => Directory('${_folder.path}/${download.folder}');

  File _fileOf(Download download, DownloadSource source) =>
      File('${_folderOf(download).path}/${source.member ?? source.address.pathSegments.last}');

  /// How large it is, or null if it cannot be downloaded for this device.
  int? sizeOf(Download download) => _sourceOf(download)?.bytes;

  /// The file, if it is there.
  File? find(Download download) {
    final source = _sourceOf(download);
    if (source == null) return null;
    final file = _fileOf(download, source);
    return file.existsSync() ? file : null;
  }

  /// Downloads it, and says how many bytes have arrived. It is there when the stream ends. Whoever stops
  /// listening stops the download. Throws a [DownloadException].
  Stream<int> fetch(Download download) async* {
    final source = _sourceOf(download)!;
    // Only what is complete and right gets the name under which it is looked for.
    final unfinished = Directory('${_folderOf(download).path}$_unfinished');
    try {
      if (unfinished.existsSync()) await unfinished.delete(recursive: true);
      await unfinished.create(recursive: true);
      final file = File('${unfinished.path}/${source.address.pathSegments.last}');
      // Not `yield*`, which passes on errors without throwing them here.
      await for (final received in _write(source, file)) {
        yield received;
      }
      if (source.member case final member?) {
        await _unpack(file, unfinished);
        if (!File('${unfinished.path}/$member').existsSync()) {
          throw const DownloadException(DownloadProblem.wrongFile);
        }
        await file.delete();
      }
      final folder = _folderOf(download);
      if (folder.existsSync()) await folder.delete(recursive: true);
      await unfinished.rename(folder.path);
    } on OnlineException catch (error) {
      throw DownloadException(
        error.problem == OnlineProblem.notConnected
            ? DownloadProblem.notConnected
            : DownloadProblem.siteFailed,
      );
    } on FileSystemException {
      throw const DownloadException(DownloadProblem.notSaved);
    } finally {
      // It may be gone already, or still be in use. Then the next start of the app removes it.
      try {
        if (unfinished.existsSync()) await unfinished.delete(recursive: true);
      } on FileSystemException {
        // See above.
      }
    }
  }

  static const _unfinished = '.unfinished';

  Stream<int> _write(DownloadSource source, File file) async* {
    Digest? digest;
    final hash = sha256.startChunkedConversion(
      ChunkedConversionSink.withCallback((digests) => digest = digests.single),
    );
    final out = await file.open(mode: FileMode.write);
    var received = 0;
    var told = 0;
    try {
      await for (final bytes in _fetch(source.address)) {
        received += bytes.length;
        // Nobody can fill the disk by sending something else.
        if (received > source.bytes) throw const DownloadException(DownloadProblem.wrongFile);
        hash.add(bytes);
        await out.writeFrom(bytes);
        // Often enough for a bar that moves smoothly.
        if (received - told > source.bytes / 200) yield told = received;
      }
    } finally {
      await out.close();
    }
    hash.close();
    if (received != source.bytes || '$digest' != source.sha256) {
      throw const DownloadException(DownloadProblem.wrongFile);
    }
    yield received;
  }

  /// Windows and Linux both have `tar`, and that of Windows can read zip files.
  static Future<void> _unpack(File archive, Directory folder) async {
    final tar = Platform.isWindows
        ? '${Platform.environment['SystemRoot']}\\System32\\tar.exe'
        : 'tar';
    try {
      final result = await Process.run(tar, ['-xf', archive.path, '-C', folder.path]);
      if (result.exitCode != 0) throw const DownloadException(DownloadProblem.notSaved);
    } on ProcessException {
      throw const DownloadException(DownloadProblem.notSaved);
    }
  }

  /// Deletes it. A program can only be deleted once it has ended, which may take a moment.
  Future<void> delete(Download download) async {
    final folder = _folderOf(download);
    for (var attempt = 1; folder.existsSync(); attempt++) {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        if (attempt == 20) throw const DownloadException(DownloadProblem.notSaved);
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  }

  /// Deletes older versions, and what was not finished when the app was closed.
  Future<void> _removeLeftovers() async {
    if (!_folder.existsSync()) return;
    final known = {for (final download in Download.values) download.folder};
    try {
      await for (final entry in _folder.list()) {
        final name = entry.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty);
        if (!known.contains(name)) await entry.delete(recursive: true);
      }
    } on FileSystemException {
      // There is another chance when the app is started again.
    }
  }
}
