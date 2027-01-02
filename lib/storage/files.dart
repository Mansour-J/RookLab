import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks where to save a file that should be called [name], and writes it there. Returns whether that was
/// done: the user can also change their mind. Tests replace it.
final saveFileProvider = Provider<Future<bool> Function(String name, Uint8List bytes)>(
  (ref) => _saveFile,
);

/// Asks for one file, and returns what is in it, or null if none was chosen. Tests replace it.
final openFileProvider = Provider<Future<Uint8List?> Function()>(
  (ref) =>
      () async => (await openFile())?.readAsBytes(),
);

/// A file that the user has chosen.
typedef ChosenFile = ({String name, Uint8List bytes});

/// Lets the user choose files with games. Empty if they choose none. Tests replace it.
final choosePgnFilesProvider = Provider<Future<List<ChosenFile>> Function()>(
  (ref) => _choosePgnFiles,
);

Future<List<ChosenFile>> _choosePgnFiles() async => [
  for (final file in await _chooseFiles('PGN', const ['pgn', 'txt']))
    (name: file.name, bytes: await file.readAsBytes()),
];

/// A file that can be larger than the memory. [open] begins to read it from the start.
typedef ChosenBook = ({String name, Stream<List<int>> Function() open});

/// Lets the user choose books: files with games, or with pages. Empty if they choose none. Tests replace it.
final chooseBooksProvider = Provider<Future<List<ChosenBook>> Function()>(
  (ref) =>
      () async => [
        for (final file in await _chooseFiles('PDF, ePub, DjVu, PGN', const [
          'pdf',
          'epub',
          'djvu',
          'djv',
          'pgn',
          'txt',
        ]))
          (name: file.name, open: file.openRead),
      ],
);

Future<List<XFile>> _chooseFiles(String label, List<String> extensions) {
  final isDesktop = switch (defaultTargetPlatform) {
    TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
    _ => false,
  };
  return openFiles(
    // Phones do not know what a PGN file is, and would not let anybody choose one.
    acceptedTypeGroups: isDesktop ? [XTypeGroup(label: label, extensions: extensions)] : const [],
  );
}

/// file_selector cannot ask this on phones. The other side is in MainActivity.kt and AppDelegate.swift.
const _channel = MethodChannel('app.rooklab/files');

Future<bool> _saveFile(String name, Uint8List bytes) async {
  if (const {TargetPlatform.android, TargetPlatform.iOS}.contains(defaultTargetPlatform)) {
    return await _channel.invokeMethod<bool>('save', {'name': name, 'bytes': bytes}) ?? false;
  }
  final extension = name.split('.').last;
  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: [
      XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
    ],
  );
  if (location == null) return false;
  // Not every system adds the end of the name. A dot can also be part of it, as in "Anna vs. Bob".
  final path = location.path.contains(RegExp(r'\.[a-zA-Z]\w*$'))
      ? location.path
      : '${location.path}.$extension';
  await XFile.fromData(bytes, name: name).saveTo(path);
  return true;
}
