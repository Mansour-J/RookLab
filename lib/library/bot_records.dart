import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/bot_game_table.dart';
import 'package:rooklab/storage/database.dart';

/// How the user has done against each bot, by its name, which also says how strong it is. The one that they
/// played last comes first.
final botRecordsProvider = NotifierProvider<BotRecords, Map<String, BotRecord>>(BotRecords.new);

class BotRecords extends Notifier<Map<String, BotRecord>> {
  BotGameTable get _table => BotGameTable(ref.read(databaseProvider));

  @override
  Map<String, BotRecord> build() {
    ref.watch(restoredProvider);
    return BotGameTable(ref.watch(databaseProvider)).readAll();
  }

  /// Counts a game against [bot]. Its [id] should be the one that it has in the library, so that it does not
  /// count again when it comes back from a backup.
  void add(String id, {required String bot, required BotGameOutcome outcome}) {
    _table.add(id, bot: bot, outcome: outcome, playedAt: DateTime.now());
    state = _table.readAll();
  }

  /// Forgets all of them. The games stay in the library.
  void reset() {
    _table.deleteAll();
    state = const {};
  }
}
