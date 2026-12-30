import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks for a folder, and returns where it is, or null if none was chosen. Only for desktops. Tests
/// replace it.
final chooseFolderProvider = Provider<Future<String?> Function()>((ref) => getDirectoryPath);

/// The same for a program.
final chooseProgramProvider = Provider<Future<String?> Function()>((ref) => _chooseProgram);

Future<String?> _chooseProgram() async {
  final file = await openFile(
    // Elsewhere the name of a program says nothing.
    acceptedTypeGroups: defaultTargetPlatform == TargetPlatform.windows
        ? const [
            XTypeGroup(label: 'EXE', extensions: ['exe']),
          ]
        : const [],
  );
  return file?.path;
}
