import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';

/// Overridden in `loadApp`, which opens it.
final downloadStoreProvider = Provider<DownloadStore>(
  (ref) => throw StateError('downloadStoreProvider has no value until loadApp() overrides it.'),
);

/// What is a part of the app on this device, and so needs no download. Overridden in `loadApp`.
final builtInProvider = Provider<Set<Download>>((ref) => const {});

sealed class DownloadStatus {
  const DownloadStatus();

  /// Whether it can be used.
  bool get isReady => switch (this) {
    BuiltIn() || Downloaded() => true,
    Downloading(:final older) => older != null,
    NotDownloaded() => false,
  };
}

final class BuiltIn extends DownloadStatus {
  const BuiltIn();
}

final class Downloaded extends DownloadStatus {
  const Downloaded(this.file, {this.isOlder = false, this.problem});

  final File file;

  /// Whether there is a newer version to download. Until then this one will do.
  final bool isOlder;

  /// Why the last attempt to get the newer version failed.
  final DownloadProblem? problem;
}

final class Downloading extends DownloadStatus {
  const Downloading(this.received, {this.older});

  /// In bytes. When it is all there, it is still being unpacked.
  final int received;

  /// The version that can be used until the newer one is there.
  final File? older;
}

final class NotDownloaded extends DownloadStatus {
  const NotDownloaded([this.problem]);

  /// Why the last attempt failed.
  final DownloadProblem? problem;
}

/// The user does not want to download what is needed, or not now.
class MissingDownload implements Exception {
  const MissingDownload(this.download);

  final Download download;

  @override
  String toString() => 'MissingDownload: ${download.name}';
}

final downloadsProvider = NotifierProvider<Downloads, Map<Download, DownloadStatus>>(Downloads.new);

/// Whether [Download] can be used.
final isReadyProvider = Provider.family<bool, Download>(
  (ref, download) => ref.watch(downloadsProvider)[download]!.isReady,
);

/// The file of a [Download], as long as it can be used.
final downloadedFileProvider = Provider.family<File?, Download>(
  (ref, download) => switch (ref.watch(downloadsProvider)[download]!) {
    Downloaded(:final file) => file,
    Downloading(:final older) => older,
    NotDownloaded() || BuiltIn() => null,
  },
);

class Downloads extends Notifier<Map<Download, DownloadStatus>> {
  final _running = <Download, StreamSubscription<int>>{};

  /// What is still being cleaned up. It must not take the next attempt with it.
  final _cleaning = <Download, Future<void>>{};

  final _users = <(Download, void Function())>{};

  DownloadStore get _store => ref.read(downloadStoreProvider);

  @override
  Map<Download, DownloadStatus> build() {
    ref.onDispose(() {
      for (final download in _running.values) {
        unawaited(download.cancel());
      }
    });
    final builtIn = ref.watch(builtInProvider);
    final store = ref.watch(downloadStoreProvider);
    return {
      for (final download in Download.values)
        download: builtIn.contains(download)
            ? const BuiltIn()
            : _statusIn(
                store,
                download,
                store.wasCutOff(download) ? DownloadProblem.appClosed : null,
              ),
    };
  }

  /// What there is while nothing is on its way.
  static DownloadStatus _statusIn(
    DownloadStore store,
    Download download, [
    DownloadProblem? problem,
  ]) {
    if (store.find(download) case final file?) return Downloaded(file);
    if (store.findOlder(download) case final file?) {
      return Downloaded(file, isOlder: true, problem: problem);
    }
    return NotDownloaded(problem);
  }

  void _set(Download download, DownloadStatus status) {
    if (ref.mounted) state = {...state, download: status};
  }

  /// Does nothing if it is there, or on its way.
  void start(Download download) {
    final File? older;
    switch (state[download]!) {
      case NotDownloaded():
        older = null;
      case Downloaded(:final file, isOlder: true):
        older = file;
      case Downloaded() || Downloading() || BuiltIn():
        return;
    }
    _set(download, Downloading(0, older: older));
    final arriving = switch (_cleaning[download]) {
      null => _store.fetch(download),
      final cleaning => Stream.fromFuture(cleaning).asyncExpand((_) => _store.fetch(download)),
    };
    _running[download] = arriving.listen(
      (received) => _set(download, Downloading(received, older: older)),
      onError: (Object error) {
        _running.remove(download);
        _set(
          download,
          _statusIn(
            _store,
            download,
            error is DownloadException ? error.problem : DownloadProblem.siteFailed,
          ),
        );
      },
      onDone: () {
        // An error has been told already.
        if (_running.remove(download) == null) return;
        _set(download, _statusIn(_store, download, DownloadProblem.notSaved));
      },
      cancelOnError: true,
    );
  }

  /// The user is asked about [downloads] anew, so it no longer matters why they failed before.
  void forgetProblems(Iterable<Download> downloads) {
    final failed = [
      for (final download in downloads)
        if (state[download] case NotDownloaded(problem: _?)) download,
    ];
    if (failed.isEmpty) return;
    state = {...state, for (final download in failed) download: const NotDownloaded()};
  }

  void cancel(Download download) {
    if (_running.remove(download)?.cancel() case final ending?) _cleanUp(download, ending);
    if (state[download] is Downloading) _set(download, _statusIn(_store, download));
  }

  /// Deletes it, to have the room for something else.
  Future<void> clear(Download download) async {
    if (state[download] is! Downloaded) return;
    _set(download, const NotDownloaded());
    for (final (used, letGo) in [..._users]) {
      if (used == download) letGo();
    }
    final deleting = _store.delete(download);
    _cleanUp(download, deleting);
    try {
      await deleting;
    } on DownloadException {
      if (state[download] is NotDownloaded) _set(download, _statusIn(_store, download));
    }
  }

  void _cleanUp(Download download, Future<void> work) {
    // What was stopped before may take longer to end than this.
    final before = _cleaning[download];
    late final Future<void> cleaning;
    // If it fails, there is nothing more to wait for either.
    cleaning = Future.wait([?before, work.catchError((_) {})]).whenComplete(() {
      if (_cleaning[download] == cleaning) _cleaning.remove(download)?.ignore();
    });
    _cleaning[download] = cleaning;
  }

  /// Calls [letGo] before [download] is deleted, because a program that runs cannot be. Returns how to end
  /// that.
  void Function() use(Download download, void Function() letGo) {
    final user = (download, letGo);
    _users.add(user);
    return () => _users.remove(user);
  }
}

/// What the app waits for. As long as there is something, the user is asked about it.
final wantedDownloadsProvider = NotifierProvider<WantedDownloads, Set<Download>>(
  WantedDownloads.new,
);

class WantedDownloads extends Notifier<Set<Download>> {
  final _answers = <Download, Completer<void>>{};

  @override
  Set<Download> build() {
    ref.listen(downloadsProvider, (before, downloads) {
      // Not from isReadyProvider, which may not have heard of it yet.
      final ready = _answers.keys.where((it) => downloads[it]!.isReady).toList();
      for (final download in ready) {
        _answers.remove(download)!.complete();
      }
      // Without a problem, it was the user who ended it.
      refuse({
        for (final download in _answers.keys)
          if ((before?[download], downloads[download]) case (
            Downloading(),
            NotDownloaded(problem: null),
          ))
            download,
      });
    });
    return const {};
  }

  /// Asks the user for [download], who can refuse. Then this throws a [MissingDownload]. Returns when it
  /// is there.
  Future<void> ask(Download download) async {
    if (ref.read(isReadyProvider(download))) return;
    final answer = _answers.putIfAbsent(download, Completer<void>.new);
    // Not while widgets or providers are being built.
    scheduleMicrotask(_tell);
    await answer.future;
  }

  /// The user does not want [downloads] now.
  void refuse(Set<Download> downloads) {
    for (final download in downloads) {
      _answers.remove(download)
        // Nobody may be waiting any more.
        ?..future.ignore()
        ..completeError(MissingDownload(download));
    }
    _tell();
  }

  void _tell() {
    if (ref.mounted && !(state.length == _answers.length && state.containsAll(_answers.keys))) {
      state = {..._answers.keys};
    }
  }
}
