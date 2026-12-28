// Checks that the tests run enough of the code:
//
//     flutter test --coverage
//     dart tool/coverage.dart
//
// Every folder has to reach the goal by itself, because a folder that hardly any test looks at would not be
// noticed in a total. The folders without screens are mostly tested directly and the others through the app, so
// this holds both kinds of tests to the goal. What needs a real device is left to the integration test.
import 'dart:io';

/// How many of a hundred lines have to run.
const _goal = 98;

/// What only works with a program, a loudspeaker or a browser. `integration_test` is for these.
const _onDevices = {
  'lib/main.dart',
  'lib/engine/engine_connection.dart',
  'lib/signals/sound_player.dart',
  'lib/updates/open_page.dart',
};

/// Reads the reports with the names in [arguments], and counts a line that ran in any of them.
void main(List<String> arguments) {
  for (final path in _onDevices) {
    if (!File(path).existsSync()) throw StateError('$path is gone, but tool/coverage.dart has it');
  }

  /// Whether each line ran, by folder and file.
  final folders = <String, Map<String, Map<int, bool>>>{};
  for (final report in arguments.isEmpty ? const ['coverage/lcov.info'] : arguments) {
    var lines = <int, bool>{};
    for (final entry in File(report).readAsLinesSync()) {
      if (entry.startsWith('SF:')) {
        final path = entry.substring(3).replaceAll(r'\', '/');
        final isCounted = !path.startsWith('lib/l10n/') && !_onDevices.contains(path);
        lines = isCounted ? (folders[_folderOf(path)] ??= {})[path] ??= {} : {};
      } else if (entry.startsWith('DA:')) {
        final [line, times, ...] = entry.substring(3).split(',').map(int.parse).toList();
        lines[line] = (lines[line] ?? false) || times > 0;
      }
    }
  }

  final results = [
    for (final MapEntry(key: folder, value: files) in folders.entries)
      (
        folder: folder,
        files: files,
        percent: 100 * _count(files.values, ran: true) / _count(files.values),
      ),
  ]..sort((a, b) => a.percent.compareTo(b.percent));
  for (final (:folder, :files, :percent) in results) {
    stdout.writeln('${percent.toStringAsFixed(1).padLeft(5)}%  $folder');
    if (percent >= _goal) continue;
    exitCode = 1;
    for (final MapEntry(key: path, value: lines) in files.entries) {
      final missing = [
        for (final MapEntry(key: line, value: ran) in lines.entries)
          if (!ran) line,
      ];
      if (missing.isNotEmpty) stdout.writeln('          $path: ${missing.join(', ')}');
    }
  }
  if (exitCode != 0) stdout.writeln('Tests have to run $_goal% of the lines in every folder.');
}

int _count(Iterable<Map<int, bool>> files, {bool? ran}) =>
    files.expand((lines) => lines.values).where((it) => ran == null || it == ran).length;

/// Like in test/architecture_test.dart: `lib/features/board` for a feature, otherwise `lib/chess`.
String _folderOf(String path) =>
    path.split('/').take(path.startsWith('lib/features/') ? 3 : 2).join('/');
