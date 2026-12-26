import 'dart:async';
import 'dart:io';

import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';

/// Downloads that arrive when a test says so.
class FakeDownloads implements DownloadStore {
  FakeDownloads([Set<Download> existing = const {}]) : existing = {...existing};

  final Set<Download> existing;
  final _arriving = <Download, StreamController<int>>{};

  static const size = 80 << 20;

  Set<Download> get running => _arriving.keys.toSet();

  void receive(Download download, int bytes) => _arriving[download]!.add(bytes);

  void finish(Download download) {
    existing.add(download);
    unawaited(_arriving.remove(download)!.close());
  }

  void fail(Download download, DownloadProblem problem) =>
      _arriving.remove(download)!.addError(DownloadException(problem));

  @override
  int? sizeOf(Download download) => size;

  @override
  File? find(Download download) => existing.contains(download) ? File(download.folder) : null;

  @override
  Stream<int> fetch(Download download) => (_arriving[download] = StreamController(
    onCancel: () async => _arriving.remove(download),
  )).stream;

  @override
  Future<void> delete(Download download) async => existing.remove(download);
}
