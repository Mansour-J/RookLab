import 'dart:async';
import 'dart:convert' show ByteConversionSink, ChunkedConversionSink;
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

  noRoom,

  /// It could not be written for another reason.
  notSaved,

  /// The app was closed in the middle, by the user or the system. It only finds out when it is started again.
  appClosed,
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
  Set<Download> _cutOff = const {};
  final DownloadSource? Function(Download) _sourceOf;

  Directory _folderOf(Download download) => Directory('${_folder.path}/${download.folder}');

  File _fileOf(Download download, DownloadSource source) =>
      File('${_folderOf(download).path}/${source.member ?? source.address.pathSegments.last}');

  /// Whether it was on its way when the app was closed the last time.
  bool wasCutOff(Download download) => _cutOff.contains(download);

  /// How large it is, or null if it cannot be downloaded for this device.
  int? sizeOf(Download download) => _sourceOf(download)?.bytes;

  /// How much room the file takes, if that is known and not the same as [sizeOf].
  int? unpackedSizeOf(Download download) => _sourceOf(download)?.unpackedBytes;

  /// The file of an older version that can still be used, if there is one.
  File? findOlder(Download download) {
    final source = _sourceOf(download);
    if (source == null) return null;
    final folders = _olderFoldersOf(download).toList()..sort((a, b) => b.path.compareTo(a.path));
    return folders
        .map(
          (folder) => File('${folder.path}/${source.member ?? source.address.pathSegments.last}'),
        )
        .where((file) => file.existsSync())
        .firstOrNull;
  }

  Iterable<Directory> _olderFoldersOf(Download download) {
    final start = download.olderFolders;
    if (start == null || !_folder.existsSync()) return const [];
    return _folder.listSync().whereType<Directory>().where((folder) {
      final name = _nameOf(folder);
      return name.startsWith(start) && name != download.folder && !name.endsWith(_unfinished);
    });
  }

  static String _nameOf(FileSystemEntity entry) =>
      entry.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty);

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
      final isPackedAlone = source.unpackedBytes != null;
      final file = File(
        '${unfinished.path}/${isPackedAlone ? source.member : source.address.pathSegments.last}',
      );
      // Not `yield*`, which passes on errors without throwing them here.
      await for (final received in _write(source, file)) {
        yield received;
      }
      if (source.member case final member? when !isPackedAlone) {
        await _unpack(file, unfinished);
        if (!File('${unfinished.path}/$member').existsSync()) {
          throw const DownloadException(DownloadProblem.wrongFile);
        }
        await file.delete();
      }
      final folder = _folderOf(download);
      if (folder.existsSync()) await folder.delete(recursive: true);
      await unfinished.rename(folder.path);
      // Now nobody needs them any more.
      await _removeOlder(download);
    } on OnlineException catch (error) {
      throw DownloadException(
        error.problem == OnlineProblem.notConnected
            ? DownloadProblem.notConnected
            : DownloadProblem.siteFailed,
      );
    } on FileSystemException catch (error) {
      throw DownloadException(_isFull(error) ? DownloadProblem.noRoom : DownloadProblem.notSaved);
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

  /// The codes that the systems have for a full disk, or for one that is full for this user.
  static bool _isFull(FileSystemException error) => switch (error.osError?.errorCode) {
    39 || 112 => Platform.isWindows,
    28 || 69 || 122 => !Platform.isWindows,
    _ => false,
  };

  Future<void> _removeOlder(Download download) async {
    for (final folder in _olderFoldersOf(download)) {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        // Something may still be reading it. The next start of the app removes it.
      }
    }
  }

  /// Unpacks on the way what is only packed with gzip, so that there need not be room for both.
  Stream<int> _write(DownloadSource source, File file) async* {
    Digest? digest;
    final hash = sha256.startChunkedConversion(
      ChunkedConversionSink.withCallback((digests) => digest = digests.single),
    );
    final unpackedBytes = source.unpackedBytes;
    final unpacked = _Unpacked();
    final unpacker = unpackedBytes == null
        ? null
        : gzip.decoder.startChunkedConversion(ByteConversionSink.from(unpacked));
    final out = await file.open(mode: FileMode.write);
    var received = 0;
    var written = 0;
    var told = 0;
    Future<void> writeUnpacked() async {
      for (final bytes in unpacked.take()) {
        written += bytes.length;
        if (written > unpackedBytes!) throw const DownloadException(DownloadProblem.wrongFile);
        await out.writeFrom(bytes);
      }
    }

    try {
      await for (final bytes in _fetch(source.address)) {
        received += bytes.length;
        // Nobody can fill the disk by sending something else.
        if (received > source.bytes) throw const DownloadException(DownloadProblem.wrongFile);
        hash.add(bytes);
        if (unpacker == null) {
          await out.writeFrom(bytes);
        } else {
          unpacker.add(bytes);
          await writeUnpacked();
        }
        // Often enough for a bar that moves smoothly.
        if (received - told > source.bytes / 200) yield told = received;
      }
      if (received == source.bytes) unpacker?.close();
      await writeUnpacked();
    } on FormatException {
      throw const DownloadException(DownloadProblem.wrongFile);
    } finally {
      unpacked.close();
      await out.close();
    }
    hash.close();
    if (received != source.bytes || '$digest' != source.sha256 || written != (unpackedBytes ?? 0)) {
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
    for (final folder in [_folderOf(download), ..._olderFoldersOf(download)]) {
      await _delete(folder);
    }
  }

  Future<void> _delete(Directory folder) async {
    for (var attempt = 1; folder.existsSync(); attempt++) {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        if (attempt == 20) throw const DownloadException(DownloadProblem.notSaved);
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  }

  /// Deletes older versions that are of no use, and what was not finished when the app was closed.
  Future<void> _removeLeftovers() async {
    if (!_folder.existsSync()) return;
    _cutOff = {
      for (final download in Download.values)
        if (Directory('${_folderOf(download).path}$_unfinished').existsSync()) download,
    };
    final known = {
      for (final download in Download.values) ...[
        download.folder,
        if (find(download) == null)
          if (findOlder(download) case final file?) _nameOf(file.parent),
      ],
    };
    try {
      await for (final entry in _folder.list()) {
        if (!known.contains(_nameOf(entry))) await entry.delete(recursive: true);
      }
    } on FileSystemException {
      // There is another chance when the app is started again.
    }
  }
}

/// What has been unpacked, until somebody takes it.
class _Unpacked implements Sink<List<int>> {
  var _parts = <List<int>>[];

  @override
  void add(List<int> data) => _parts.add(data);

  List<List<int>> take() {
    final parts = _parts;
    _parts = [];
    return parts;
  }

  @override
  void close() {}
}
