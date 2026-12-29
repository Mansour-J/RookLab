import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// Where the user keeps tablebases, if they have any: files that know how every position with a few pieces
/// ends. It is a folder on this computer, so it is not in a backup.
final tablebaseFolderProvider = SettingProvider<String?>(
  () => Setting.free(
    PreferenceKey.tablebaseFolder,
    read: (text) => text.isEmpty ? null : text,
    write: (folder) => folder ?? '',
    fallback: null,
  ),
);

/// What is in that folder. Null if there is none. It is looked at again whenever the engine starts.
final tablebasesProvider = FutureProvider.autoDispose<Tablebases?>((ref) async {
  final folder = ref.watch(tablebaseFolderProvider);
  if (folder == null || !ref.watch(engineDeviceProvider).isUnrestricted) return null;
  return Tablebases.find(folder);
}, retry: (_, _) => null);

/// For a provider that starts an engine: where that finds tablebases. This is null if the user has none, and
/// then there is nothing to wait for. If they cannot be used, the user is told, and the engine does without.
Future<String?>? tablebasePathFor(Ref ref) {
  if (ref.watch(tablebaseFolderProvider) == null) return null;
  final tablebases = ref.watch(tablebasesProvider.future);
  final troubles = ref.read(engineTroublesProvider.notifier);
  return () async {
    switch (await tablebases) {
      case UsableTablebases(:final path):
        troubles.remove(EngineTrouble.tablebases);
        return path;
      case UnusableTablebases():
        troubles.add(EngineTrouble.tablebases);
        return null;
      case null:
        return null;
    }
  }();
}

/// What is in a folder that should have tablebases.
sealed class Tablebases {
  const Tablebases();

  /// The names of files for [Syzygy](https://www.chessprogramming.org/Syzygy_Bases), such as `KRPvKR.rtbw`.
  /// One of the two kinds says who wins, and the other how to get there.
  static final _file = RegExp(r'^(K[QRBNP]*)v(K[QRBNP]*)\.rtb([wz])$');

  /// Looks for files in the folder at [path] and in those right inside it. Many people keep the large ones
  /// for six pieces apart from the others.
  static Future<Tablebases> find(String path) async {
    final tables = <File>[];
    try {
      final within = <Directory>[];
      await for (final entry in Directory(path).list()) {
        if (entry is File && _isTable(entry)) tables.add(entry);
        if (entry is Directory) within.add(entry);
      }
      for (final folder in within) {
        try {
          tables.addAll([
            await for (final entry in folder.list())
              if (entry is File && _isTable(entry)) entry,
          ]);
        } on FileSystemException {
          // One that nobody may look into, such as those that Windows has on every disk.
        }
      }
      final names = [
        for (final table in tables)
          if (_nameOf(table) case final name when name.endsWith('w')) name,
      ];
      if (names.isEmpty) return const UnusableTablebases(TablebaseProblem.empty);
      for (final table in tables) {
        // Stockfish ends at once when it comes across such a file.
        if (await table.length() % 64 != 16) {
          return UnusableTablebases(TablebaseProblem.damaged, file: _nameOf(table));
        }
      }
      final folders = {for (final table in tables) table.parent.path};
      if (folders.any(_isUnspeakable)) return const UnusableTablebases(TablebaseProblem.name);
      return UsableTablebases(
        path: folders.join(_separator),
        count: names.length,
        pieces: names.map(_piecesIn).reduce((a, b) => a > b ? a : b),
      );
    } on FileSystemException {
      return const UnusableTablebases(TablebaseProblem.gone);
    }
  }

  static String _nameOf(File file) => file.uri.pathSegments.last;

  static bool _isTable(File file) => _file.hasMatch(_nameOf(file));

  static int _piecesIn(String name) {
    final match = _file.firstMatch(name)!;
    return match[1]!.length + match[2]!.length;
  }

  static final _separator = Platform.isWindows ? ';' : ':';

  /// An engine takes one line of text, with the folders in a row, and makes one space of several.
  static bool _isUnspeakable(String path) =>
      path.contains(_separator) || path.contains(RegExp(r'[\x00-\x1f]|\s\s|\s$'));
}

final class UsableTablebases extends Tablebases {
  const UsableTablebases({required this.path, required this.count, required this.pieces});

  /// All the folders, as an engine wants to have them.
  final String path;

  /// How many different sets of pieces there are, and how many pieces there are at most, with the kings.
  final int count;
  final int pieces;
}

final class UnusableTablebases extends Tablebases {
  const UnusableTablebases(this.problem, {this.file});

  final TablebaseProblem problem;

  /// The file that has the problem, if it is a single one.
  final String? file;
}

enum TablebaseProblem {
  /// The folder is no longer there, or cannot be read.
  gone,

  /// There are no tablebases in it.
  empty,

  /// One of the files is not whole.
  damaged,

  /// The folder has a name that cannot be told to an engine.
  name,
}
