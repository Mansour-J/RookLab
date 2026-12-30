import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/repertoire_table.dart';
import 'package:rooklab/storage/setting.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/training.dart';

/// A repertoire that the user keeps.
typedef SavedRepertoire = ({String id, String name, Repertoire repertoire});

final savedRepertoiresProvider = NotifierProvider<SavedRepertoires, List<SavedRepertoire>>(
  SavedRepertoires.new,
);

/// A repertoire has to answer what comes up at least once in so many games.
final repertoireLimitProvider = SettingProvider<int>(
  () => Setting(
    PreferenceKey.repertoireLimit,
    choices: {for (final games in repertoireLimits) '$games': games},
    fallback: 100,
  ),
);

const repertoireLimits = [50, 100, 250, 1000];

/// How well the repertoire with this identifier is prepared. Null while the book is loading, or if the
/// repertoire was deleted.
final coverageProvider = Provider.autoDispose.family<Coverage?, String>((ref, id) {
  final book = ref.watch(openingBookProvider).value;
  final repertoire = ref.watch(
    savedRepertoiresProvider.select(
      (all) => all.where((it) => it.id == id).firstOrNull?.repertoire,
    ),
  );
  if (book == null || repertoire == null) return null;
  return Coverage.of(repertoire, book, oneIn: ref.watch(repertoireLimitProvider));
});

/// The repertoires of the user, the oldest first.
class SavedRepertoires extends Notifier<List<SavedRepertoire>> {
  RepertoireTable get _table => RepertoireTable(ref.read(databaseProvider));

  DateTime get _now => ref.read(clockProvider)();

  @override
  List<SavedRepertoire> build() {
    ref.watch(restoredProvider);
    return List.unmodifiable([
      for (final row in _table.readAll())
        (
          id: row.id,
          name: row.name,
          repertoire: Repertoire(Side.values.byName(row.side), readGame(row.pgn).game),
        ),
    ]);
  }

  /// Null if it was deleted.
  SavedRepertoire? find(String id) => state.where((it) => it.id == id).firstOrNull;

  /// Returns its identifier.
  String add(String name, Repertoire repertoire) {
    final id = newId();
    _save((id: id, name: name, repertoire: repertoire));
    return id;
  }

  void rename(String id, String name) {
    if (find(id) case final saved?) _save((id: id, name: name, repertoire: saved.repertoire));
  }

  /// Keeps [game] as the moves of the repertoire.
  void change(String id, Game game) {
    if (find(id) case final saved? when !identical(saved.repertoire.game.start, game.start)) {
      _save((id: id, name: saved.name, repertoire: Repertoire(saved.repertoire.side, game)));
    }
  }

  /// Returns how to bring it back.
  void Function() delete(String id) {
    final saved = find(id);
    if (saved == null) return () {};
    final index = state.indexOf(saved);
    _table.delete(id, now: _now);
    state = List.unmodifiable([...state]..removeAt(index));
    return () => _save(saved, at: index);
  }

  void _save(SavedRepertoire saved, {int? at}) {
    final (:id, :name, :repertoire) = saved;
    _table.save((
      id: id,
      name: name,
      side: repertoire.side.name,
      pgn: writePgn(repertoire.game),
    ), now: _now);
    final index = state.indexWhere((it) => it.id == id);
    final others = [...state];
    if (index >= 0) {
      others[index] = saved;
    } else {
      others.insert((at ?? others.length).clamp(0, others.length), saved);
    }
    state = List.unmodifiable(others);
  }
}

/// The repertoire that [game] followed the longest, and where it left that. Null if there is none.
({SavedRepertoire saved, Departure departure})? departureIn(
  List<SavedRepertoire> repertoires,
  Game game,
  Side side,
) {
  ({SavedRepertoire saved, Departure departure})? longest;
  for (final saved in repertoires) {
    if (saved.repertoire.side != side) continue;
    final departure = Departure.of(game, saved.repertoire);
    if (departure != null && departure.ply > (longest?.departure.ply ?? 0)) {
      longest = (saved: saved, departure: departure);
    }
  }
  return longest;
}
