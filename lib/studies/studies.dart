import 'package:clock/clock.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/study_table.dart';

/// A position or a game that the user keeps, with everything they have added to it.
final class Study {
  Study({
    required this.id,
    required this.name,
    required this.side,
    required Game this._game,
    required this.addedAt,
    this.folder,
    this.tags = const {},
    this.openedAt,
  }) : _pgn = null;

  Study._read(StudyRow row)
    : id = row.id,
      folder = row.folder,
      name = row.name,
      side = Side.values.byName(row.side),
      tags = Set.unmodifiable(row.tags.split('\n').where((tag) => tag.isNotEmpty)),
      addedAt = row.addedAt,
      openedAt = row.openedAt,
      _game = null,
      _pgn = row.pgn;

  final String id;

  /// The identifier of the folder that it is in. Without one it is in the inbox.
  final String? folder;
  final String name;

  /// The side that the user studies. It is at the bottom of the board.
  final Side side;
  final Set<String> tags;
  final DateTime addedAt;
  final DateTime? openedAt;

  final Game? _game;
  final String? _pgn;

  /// Opened at the start. Read only when somebody wants to see it: there can be thousands.
  late final Game game = _game ?? readGame(_pgn!).game;

  late final String pgn = _pgn ?? writePgn(_game!);

  Study copyWith({
    String? Function()? folder,
    String? name,
    Side? side,
    Game? game,
    Set<String>? tags,
    DateTime? openedAt,
  }) => Study(
    id: id,
    folder: folder == null ? this.folder : folder(),
    name: name ?? this.name,
    side: side ?? this.side,
    game: game ?? this.game,
    tags: tags ?? this.tags,
    addedAt: addedAt,
    openedAt: openedAt ?? this.openedAt,
  );

  StudyRow get _row => (
    id: id,
    folder: folder,
    name: name,
    side: side.name,
    pgn: pgn,
    tags: tags.join('\n'),
    cards: null,
    goal: null,
    addedAt: addedAt,
    openedAt: openedAt,
  );
}

final studiesProvider = NotifierProvider<Studies, List<Study>>(Studies.new);

/// The study with this identifier, or null if it was deleted.
final studyProvider = Provider.autoDispose.family<Study?, String>(
  (ref, id) =>
      ref.watch(studiesProvider.select((all) => all.where((it) => it.id == id).firstOrNull)),
);

/// The studies of the user, the oldest first.
class Studies extends Notifier<List<Study>> {
  StudyTable get _table => StudyTable(ref.read(databaseProvider));

  @override
  List<Study> build() {
    ref.watch(restoredProvider);
    return List.unmodifiable([
      for (final row in StudyTable(ref.watch(databaseProvider)).readAll()) Study._read(row),
    ]);
  }

  Study? find(String id) => state.where((it) => it.id == id).firstOrNull;

  /// Keeps a [game], which can be a mere position. Without a [folder] it goes to the inbox. Returns its identifier.
  String add({
    required String name,
    required Game game,
    required Side side,
    String? folder,
    Set<String> tags = const {},
  }) {
    final study = Study(
      id: newId(),
      name: name,
      game: game,
      side: side,
      folder: folder,
      tags: tags,
      addedAt: clock.now(),
    );
    _save(study);
    return study.id;
  }

  /// Keeps what [change] makes of the study.
  void change(String id, Study Function(Study study) change) {
    if (find(id) case final study?) _save(change(study));
  }

  /// Returns how to bring it back.
  void Function() delete(String id) {
    final study = find(id);
    if (study == null) return () {};
    final index = state.indexOf(study);
    _table.delete(id, now: clock.now());
    state = List.unmodifiable([...state]..removeAt(index));
    return () => _save(study, at: index);
  }

  void _save(Study study, {int? at}) {
    _table.save(study._row, now: clock.now());
    final index = state.indexWhere((it) => it.id == study.id);
    final all = [...state];
    if (index >= 0) {
      all[index] = study;
    } else {
      all.insert((at ?? all.length).clamp(0, all.length), study);
    }
    state = List.unmodifiable(all);
  }
}
