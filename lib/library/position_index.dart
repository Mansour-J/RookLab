import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/position_work.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/position_table.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:sqlite3/sqlite3.dart';

/// How far the index of positions is.
final class IndexState {
  const IndexState({this.revision = 0, this.done = 0, this.total = 0});

  /// Goes up whenever there is something else in the index.
  final int revision;

  /// How many games of the library have been read, and how many there are to read. Both are 0 if that is over.
  final int done;
  final int total;

  bool get isComplete => total == 0;
}

/// Keeps the index in step with the library, in the background.
final positionIndexProvider = NotifierProvider<PositionIndex, IndexState>(PositionIndex.new);

class PositionIndex extends Notifier<IndexState> {
  /// The progress shows after each of these.
  static const _batch = 200;

  bool _isBusy = false;

  /// Whether the library has changed since the last look at it.
  bool _hasNews = false;

  /// What is being written. Null if nothing is.
  Future<void>? _last;

  PositionStore get _store => ref.read(positionStoreProvider);

  @override
  IndexState build() {
    ref
      ..watch(positionStoreProvider)
      ..listen(gameLibraryProvider, (_, _) => unawaited(_keepUp()));
    scheduleMicrotask(() => unawaited(_keepUp()));
    return const IndexState();
  }

  /// Adds games that are not in the library, and remembers where to go on: [next] is that of the last page.
  Future<void> addLoaded(
    GameSite site,
    String name,
    List<OnlineGame> games, {
    required String? next,
  }) async {
    await _do(
      PositionWork(
        jobs: [for (final game in games) LoadedGameJob(game)],
        page: (site: site, name: name, next: next),
      ),
    );
    if (ref.mounted) _tell(done: state.done, total: state.total);
  }

  Future<void> _keepUp() async {
    _hasNews = true;
    if (_isBusy) return;
    _isBusy = true;
    var mayRemake = true;
    try {
      while (_hasNews && ref.mounted) {
        _hasNews = false;
        try {
          await _catchUp();
        } on SqliteException catch (error, stackTrace) {
          reportStorageError(error, stackTrace, 'while noting positions');
          if (!mayRemake || !ref.mounted) return;
          mayRemake = false;
          _store.remake();
          _hasNews = true;
        }
      }
    } finally {
      _isBusy = false;
      if (ref.mounted && !state.isComplete) _tell();
    }
  }

  Future<void> _catchUp() async {
    final here = _store.table.readIds();
    final rows = ref.read(gameLibraryProvider);
    final missing = [
      for (final row in rows)
        if (!here.remove(row.id)) row,
    ];
    // What is left of them is gone from the library.
    if (here.isNotEmpty) {
      await _do(PositionWork(gone: here.toList(), sweeps: true));
      if (!ref.mounted) return;
      _tell(total: missing.length);
    }
    final games = GameTable(ref.read(databaseProvider));
    for (var start = 0; start < missing.length; start += _batch) {
      final end = math.min(start + _batch, missing.length);
      await _do(
        PositionWork(
          jobs: [
            for (final row in missing.getRange(start, end))
              if (games.readTexts(row.id) case (:final pgn, analysis: _))
                KeptGameJob(row.id, pgn, link: row.link),
          ],
        ),
      );
      if (!ref.mounted) return;
      final isLast = end == missing.length;
      _tell(done: isLast ? 0 : end, total: isLast ? 0 : missing.length);
    }
  }

  void _tell({int done = 0, int total = 0}) {
    if (ref.mounted) state = IndexState(revision: state.revision + 1, done: done, total: total);
  }

  /// One thing at a time, because only one can write.
  Future<void> _do(PositionWork work) async {
    while (_last != null) {
      await _last;
    }
    final store = _store;
    final done = Completer<void>();
    _last = done.future;
    try {
      switch (store.path) {
        case null:
          work.doIn(store.table);
        case final path:
          await _inBackground(path, work);
      }
    } finally {
      _last = null;
      done.complete();
    }
  }

  static Future<void> _inBackground(String path, PositionWork work) => Isolate.run(() {
    final database = PositionTable.open(path);
    try {
      work.doIn(PositionTable(database));
    } finally {
      database.close();
    }
  });
}
