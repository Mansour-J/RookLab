import 'dart:convert';
import 'dart:io';

import 'package:rooklab/updates/update_installer.dart';

/// The folder that our packages for Windows and Linux contain.
const packageRoot = 'RookLab';

/// Unpacks the file [archive] in [folder] into the folder [target] next to it, and returns the paths of
/// the files in it, below [packageRoot]. Throws an [UpdateException] if there is anything in it that is not
/// a plain file or folder with a harmless name.
///
/// Windows and Linux both have `tar`, and that of Windows can read zip files. It is started inside of
/// [folder] and told only names that we chose ourselves. So it does not matter how the folder is called.
Future<List<String>> unpackPackage(Directory folder, String archive, String target) async {
  // Before anything is written: a link could lead what comes after it to another place.
  final names = await _tar(folder, ['-tf', archive]);
  final details = await _tar(folder, ['-tvf', archive]);
  if (names.isEmpty ||
      names.length != details.length ||
      !names.every(isSafeName) ||
      // The line of a file begins with a dash, that of a folder with a d. There are links and devices too.
      !details.every((line) => line.startsWith('-') || line.startsWith('d'))) {
    throw const UpdateException(UpdateProblem.wrongFile);
  }
  await Directory('${folder.path}/$target').create();
  await _tar(folder, ['-xf', archive, '-C', target]);

  final root = Directory('${folder.path}/$target/$packageRoot');
  if (!root.existsSync()) throw const UpdateException(UpdateProblem.wrongFile);
  final files = <String>[];
  await for (final entry in root.list(recursive: true, followLinks: false)) {
    if (entry is Link) throw const UpdateException(UpdateProblem.wrongFile);
    if (entry is File) {
      files.add(entry.path.substring(root.path.length + 1).replaceAll(r'\', '/'));
    }
  }
  return files;
}

/// Whether [name], from the list of an archive, stays in the folder that it is unpacked to. Our own names
/// are simple, so anything unusual is refused rather than understood.
bool isSafeName(String name) {
  final path = name.endsWith('/') ? name.substring(0, name.length - 1) : name;
  // Without \ and : there are no other drives, no streams and no other way to write a path.
  if (!RegExp(r'^[A-Za-z0-9 !#$%&()+,\-./;=@\[\]_{}~]+$').hasMatch(path)) return false;
  final parts = path.split('/');
  return parts.first == packageRoot &&
      parts.every(
        // Windows leaves out dots and spaces at the end, which also covers `.` and `..`.
        (part) => part.isNotEmpty && !part.endsWith('.') && !part.endsWith(' '),
      );
}

Future<List<String>> _tar(Directory folder, List<String> arguments) async {
  final tar = Platform.isWindows
      ? '${Platform.environment['SystemRoot']}\\System32\\tar.exe'
      : 'tar';
  try {
    final result = await Process.run(
      tar,
      arguments,
      workingDirectory: folder.path,
      environment: {'LC_ALL': 'C'},
      stdoutEncoding: const Utf8Codec(allowMalformed: true),
      stderrEncoding: const Utf8Codec(allowMalformed: true),
    );
    if (result.exitCode != 0) throw const UpdateException(UpdateProblem.notSaved);
    return const LineSplitter().convert(result.stdout as String);
  } on ProcessException {
    throw const UpdateException(UpdateProblem.notSaved);
  }
}
