import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/position_index.dart';
import 'package:rooklab/online/game_source.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/storage/position_table.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:sqlite3/sqlite3.dart';

/// How it goes to load the games of a player for the index.
final class OpeningLoading {
  const OpeningLoading({
    this.isLoading = false,
    this.count = 0,
    this.problem,
    this.isAtEnd = false,
  });

  final bool isLoading;

  /// How many games are new since the user asked for them.
  final int count;

  /// Why it stopped, if something went wrong. What was loaded before that is kept.
  final OnlineProblem? problem;

  /// Whether there are no older games.
  final bool isAtEnd;
}

/// Loads more games of a player than anybody wants in the library, to see what they play.
final openingLoaderProvider = NotifierProvider.family<OpeningLoader, OpeningLoading, GamesOfPlayer>(
  OpeningLoader.new,
);

class OpeningLoader extends Notifier<OpeningLoading> {
  OpeningLoader(this._player);

  final GamesOfPlayer _player;

  /// It stops after this many, so that nobody loads ten years by accident. A page can have more.
  static const _enough = 500;

  bool _hasLookedForNew = false;
  bool _isStopped = false;

  PositionTable get _table => ref.read(positionStoreProvider).table;

  @override
  OpeningLoading build() {
    final page = ref.watch(positionStoreProvider).table.readPage(_player.site.name, _player.name);
    return OpeningLoading(isAtEnd: page != null && page.next == null);
  }

  /// What is being loaded still arrives.
  void stop() => _isStopped = true;

  /// Loads those that were played since the last time, and then goes on with older ones.
  Future<void> load() async {
    if (state.isLoading) return;
    final GamesOfPlayer(:site, :name) = _player;
    _isStopped = false;
    var count = 0;
    state = const OpeningLoading(isLoading: true);
    final before = _table.readPage(site.name, name);
    var isLookingForNew = !_hasLookedForNew || before == null;
    var from = isLookingForNew ? null : before.next;
    try {
      while (true) {
        final (:games, :next) = await ref.read(loadGamesProvider)(site, name, from: from);
        if (!ref.mounted) return;
        final fresh = [
          for (final game in games)
            if (!_table.hasLink(game.link)) game,
        ];
        from = next;
        // From here on, everything has been loaded before, down to where it stopped.
        final isKnown = games.isNotEmpty && fresh.isEmpty;
        if (isLookingForNew && before != null && isKnown) from = before.next;
        if (isKnown || next == null) isLookingForNew = false;
        await ref.read(positionIndexProvider.notifier).addLoaded(site, name, fresh, next: from);
        if (!ref.mounted) return;
        _hasLookedForNew = true;
        count += fresh.length;
        final isOver = from == null || count >= _enough || _isStopped;
        state = OpeningLoading(isLoading: !isOver, count: count, isAtEnd: from == null);
        if (isOver) return;
      }
    } on OnlineException catch (error) {
      if (ref.mounted) state = OpeningLoading(count: count, problem: error.problem);
    } on SqliteException catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while noting the games of a player');
      if (ref.mounted) state = OpeningLoading(count: count);
    }
  }
}
