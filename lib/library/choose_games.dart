import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/pgn_file.dart';
import 'package:rooklab/storage/files.dart';

/// Lets the user choose files with games, and returns what is in them. Empty if they choose none.
final chooseGameTextsProvider = Provider<Future<List<String>> Function()>(
  (ref) =>
      () async => [
        for (final file in await ref.read(choosePgnFilesProvider)()) decodePgn(file.bytes),
      ],
);
