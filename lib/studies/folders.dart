import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/study_table.dart';
import 'package:rooklab/studies/studies.dart';

/// All folders for studies.
final foldersProvider = NotifierProvider<Folders, FolderTree>(Folders.new);

/// Folders within folders. Without a name for it, the place above all of them is null.
final class FolderTree {
  FolderTree(List<FolderRow> all) : this._({for (final folder in all) folder.id: folder});

  FolderTree._(this._byId);

  final Map<String, FolderRow> _byId;

  FolderRow? operator [](String? id) => _byId[id];

  /// By their names.
  Iterable<FolderRow> get all => _byId.values;

  /// The folders right below [id], by their names. Those whose own place is gone are at the top, where somebody finds
  /// them: a backup can bring a folder without the one that it was in.
  List<FolderRow> below(String? id) => [
    for (final folder in all)
      if (_placeOf(folder) == id) folder,
  ];

  /// The way from the top to [id], with it.
  List<FolderRow> pathTo(String? id) {
    final path = <FolderRow>[];
    for (var folder = _byId[id]; folder != null; folder = _byId[_placeOf(folder)]) {
      path.add(folder);
    }
    return path.reversed.toList();
  }

  /// [id], and all that is below it, however deep.
  Set<String> within(String id) {
    final found = {id};
    final unread = [id];
    while (unread.isNotEmpty) {
      for (final folder in below(unread.removeLast())) {
        if (found.add(folder.id)) unread.add(folder.id);
      }
    }
    return found;
  }

  /// Where [folder] is. Two devices can put two folders into each other, and then both are at the top.
  String? _placeOf(FolderRow folder) {
    final seen = {folder.id};
    for (var id = folder.parent; id != null; id = _byId[id]?.parent) {
      if (!_byId.containsKey(id) || !seen.add(id)) return null;
    }
    return folder.parent;
  }
}

class Folders extends Notifier<FolderTree> {
  StudyTable get _table => StudyTable(ref.read(databaseProvider));

  @override
  FolderTree build() {
    ref.watch(restoredProvider);
    return FolderTree(StudyTable(ref.watch(databaseProvider)).readFolders());
  }

  /// Returns its identifier.
  String add(String name, {String? parent}) {
    final id = newId();
    _save((id: id, parent: parent, name: name));
    return id;
  }

  void rename(String id, String name) {
    if (state[id] case final folder?) _save((id: id, parent: folder.parent, name: name));
  }

  /// Puts a folder into another one. That cannot be below it.
  void move(String id, String? parent) {
    final folder = state[id];
    if (folder == null || parent != null && state.within(id).contains(parent)) return;
    _save((id: id, parent: parent, name: folder.name));
  }

  /// Deletes a folder with all that is in it. Returns how to bring all of it back.
  void Function() delete(String id) {
    final folders = [for (final it in state.within(id)) ?state[it]];
    final ids = {for (final folder in folders) folder.id};
    final studies = ref.read(studiesProvider.notifier);
    final restores = [
      for (final study in ref.read(studiesProvider))
        if (ids.contains(study.folder)) studies.delete(study.id),
    ];
    for (final folder in ids) {
      _table.deleteFolder(folder, now: clock.now());
    }
    _read();
    return () {
      folders.forEach(_save);
      for (final restore in restores.reversed) {
        restore();
      }
    };
  }

  void _save(FolderRow folder) {
    _table.saveFolder(folder, now: clock.now());
    _read();
  }

  void _read() => state = FolderTree(_table.readFolders());
}

/// In which folder a study is found. One whose folder is gone is in the inbox, which is null.
String? placeOf(Study study, FolderTree folders) => folders[study.folder]?.id;
