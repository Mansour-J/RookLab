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
}

final class BuiltIn extends DownloadStatus {
  const BuiltIn();
}

final class Downloaded extends DownloadStatus {
  const Downloaded(this.file);

  final File file;
}

final class Downloading extends DownloadStatus {
  const Downloading(this.received);

  /// In bytes. When it is all there, it is still being unpacked.
  final int received;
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
  (ref, download) => switch (ref.watch(downloadsProvider)[download]!) {
    BuiltIn() || Downloaded() => true,
    Downloading() || NotDownloaded() => false,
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
            : switch (store.find(download)) {
                final file? => Downloaded(file),
                null => const NotDownloaded(),
              },
    };
  }

  void _set(Download download, DownloadStatus status) {
    if (ref.mounted) state = {...state, download: status};
  }

  /// Does nothing if it is there, or on its way.
  void start(Download download) {
    if (state[download] is! NotDownloaded) return;
    _set(download, const Downloading(0));
    final arriving = switch (_cleaning[download]) {
      null => _store.fetch(download),
      final cleaning => Stream.fromFuture(cleaning).asyncExpand((_) => _store.fetch(download)),
    };
    _running[download] = arriving.listen(
      (received) => _set(download, Downloading(received)),
      onError: (Object error) {
        _running.remove(download);
        _set(
          download,
          NotDownloaded(error is DownloadException ? error.problem : DownloadProblem.siteFailed),
        );
      },
      onDone: () {
        // An error has been told already.
        if (_running.remove(download) == null) return;
        final file = _store.find(download);
        _set(
          download,
          file == null ? const NotDownloaded(DownloadProblem.notSaved) : Downloaded(file),
        );
      },
      cancelOnError: true,
    );
  }

  void cancel(Download download) {
    if (_running.remove(download)?.cancel() case final ending?) _cleanUp(download, ending);
    if (state[download] is Downloading) _set(download, const NotDownloaded());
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
      if (state[download] is! NotDownloaded) return;
      if (_store.find(download) case final file?) _set(download, Downloaded(file));
    }
  }

  void _cleanUp(Download download, Future<void> work) {
    // If it fails, there is nothing more to wait for either.
    late final Future<void> cleaning;
    cleaning = work.catchError((_) {}).whenComplete(() {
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
      final ready = _answers.keys.where((it) => ref.read(isReadyProvider(it))).toList();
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
