import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';

import '../support/files.dart';

void main() {
  test('what is stored is still there when the app is opened again', () async {
    final folder = useTemporaryFolder();
    final first = await openDatabase();
    first
      ..execute(
        "INSERT INTO players (site, name, is_user, seen_at) VALUES ('lichess', 'Ada', 1, 1)",
      )
      ..close();
    expect(File('${folder.path}/rooklab.db').existsSync(), isTrue);
    final second = await openDatabase();
    addTearDown(second.close);
    expect(second.select('SELECT name FROM players').single['name'], 'Ada');
    expect(second.userVersion, databaseVersion);
  });
}
