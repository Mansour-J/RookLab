import 'dart:io';

import 'package:rooklab/updates/package_files.dart';

/// Puts the files of a new version in the place of the old ones, or everything back as it was.
///
/// A file of a running program cannot be deleted or overwritten on Windows, but it can be renamed. So the
/// old files are moved aside, and the new ones, which were unpacked on the same disk, into their place.
/// Nothing is copied, so this takes a moment and needs no room. A list of the files is written first. With
/// it, everything can be put back even if the computer was turned off in between.
///
/// Only files with the name of a new one are touched. Whatever else is in the folder may belong to the user.
class FileSwap {
  FileSwap(this.folder);

  /// The folder of the app.
  final Directory folder;

  /// Everything about an update is in here, so that it is easy to clean up.
  late final work = Directory('${folder.path}/rooklab-update');

  /// The new version is unpacked to here, and is in [packageRoot] below.
  static const unpacked = 'new';

  Directory get _new => Directory('${work.path}/$unpacked/$packageRoot');
  Directory get _old => Directory('${work.path}/old');
  File get _list => File('${work.path}/files');

  // An update is started by one version and finished by the next one. So these names may never change.
  File get _isReplaced => File('${work.path}/replaced');
  File get _isStarted => File('${work.path}/started');

  // The lines of the list begin with one of these, or are the end.
  static const _changed = '=';
  static const _added = '+';
  static const _end = '.';

  /// Whether the files were being replaced when the app or the computer stopped.
  bool get isInterrupted => _list.existsSync() && !_isReplaced.existsSync();

  bool get isReplaced => _isReplaced.existsSync();

  /// Whether the new version has said that it works.
  bool get isConfirmed => _isStarted.existsSync() || !work.existsSync();

  void confirm() => _isStarted.writeAsStringSync('');

  /// Throws a [FileSystemException] if a file cannot be replaced. Then [undo] has to follow.
  Future<void> replace(List<String> files) async {
    final replaced = {
      for (final file in files)
        if (_isThere('${folder.path}/$file')) file,
    };
    // With the end, one can see that the list is complete. Before that, nothing was moved.
    final lines = [for (final file in files) '${replaced.contains(file) ? _changed : _added}$file'];
    await _list.writeAsString([...lines, _end].join('\n'), flush: true);
    for (final file in files) {
      final current = File('${folder.path}/$file');
      if (replaced.contains(file)) await _move(current, File('${_old.path}/$file'));
      await _move(File('${_new.path}/$file'), current);
    }
    await _isReplaced.writeAsString('', flush: true);
  }

  /// Puts everything back as it was before [replace], however far that came. The new version is ready for
  /// another attempt then. Returns whether all of it worked. If not, it can be tried again.
  Future<bool> undo() async {
    var isDone = true;
    try {
      if (!_list.existsSync()) return true;
      final lines = await _list.readAsLines();
      if (_isReplaced.existsSync()) await _isReplaced.delete();
      if (lines.isNotEmpty && lines.last == _end) {
        for (final line in lines.reversed.skip(1)) {
          try {
            await _putBack(line.substring(1), isAdded: line.startsWith(_added));
          } on FileSystemException {
            isDone = false;
          }
        }
      }
      if (isDone) await _list.delete();
    } on FileSystemException {
      return false;
    }
    return isDone;
  }

  Future<void> _putBack(String file, {required bool isAdded}) async {
    final current = File('${folder.path}/$file');
    final next = File('${_new.path}/$file');
    final old = File('${_old.path}/$file');
    // It was not its turn yet, so this is still the old one.
    if (!isAdded && !old.existsSync()) return;
    if (current.existsSync()) await _move(current, next);
    if (isAdded) {
      _removeEmpty(current.parent);
    } else {
      await _move(old, current);
    }
  }

  static bool _isThere(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.notFound;

  /// Removes folders that only the new version has.
  void _removeEmpty(Directory start) {
    try {
      for (var it = start; it.path.length > folder.path.length; it = it.parent) {
        it.deleteSync();
      }
    } on FileSystemException {
      // There is something in it.
    }
  }

  static const _attempts = 10;

  Future<void> _move(File from, File to) async {
    await to.parent.create(recursive: true);
    for (var attempt = 1; ; attempt++) {
      try {
        await from.rename(to.path);
        return;
      } on FileSystemException {
        // Virus scanners hold on to new files for a moment.
        if (attempt == _attempts || !Platform.isWindows || !from.existsSync()) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  }

  /// Removes what is no longer needed. That is not possible as long as the old version still runs, so
  /// it returns whether everything is gone.
  Future<bool> clear() async {
    try {
      // The notes last. If this ends in between, it is still clear what has happened.
      for (final entry in [_old, Directory('${work.path}/$unpacked'), _list, work]) {
        if (entry.existsSync()) await entry.delete(recursive: true);
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }
}
