import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lets the user choose files, and returns what is in them. Empty if they choose none. Tests replace it.
final chooseFilesProvider = Provider<Future<List<Uint8List>> Function()>((ref) => _chooseFiles);

Future<List<Uint8List>> _chooseFiles() async {
  final isDesktop = switch (defaultTargetPlatform) {
    TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
    _ => false,
  };
  final files = await openFiles(
    // Phones do not know what a PGN file is, and would not let anybody choose one.
    acceptedTypeGroups: isDesktop
        ? const [
            XTypeGroup(label: 'PGN', extensions: ['pgn', 'txt']),
          ]
        : const [],
  );
  return [for (final file in files) await file.readAsBytes()];
}

/// PGN files are in UTF-8 these days. The standard is older, and asks for Latin-1.
String decodePgn(Uint8List bytes) {
  try {
    final text = utf8.decode(bytes);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  } on FormatException {
    return latin1.decode(bytes);
  }
}
