import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/player_picture.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/player_table.dart';

import '../support/web.dart';

void main() {
  test('the picture that was there stays if the site says something odd', () async {
    final database = openTemporaryDatabase();
    addTearDown(database.close);
    final web = FakeWeb();
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        getTextProvider.overrideWithValue(web.getText),
        getBytesProvider.overrideWithValue(web.getBytes),
      ],
    );
    addTearDown(container.dispose);
    final load = container.read(loadPlayerPictureProvider);
    Uint8List? picture() =>
        container.read(playerPictureProvider((site: GameSite.lichess, name: 'Ada')));

    PlayerTable(database).see('lichess', 'Ada', at: DateTime(2026));
    web.pages['https://lichess.org/api/user/Ada'] = '{"flair": "people.wizard"}';
    web.pictures['https://lichess1.org/assets/flair/img/people.wizard.webp'] = Uint8List.fromList([
      1,
      2,
    ]);
    await load(GameSite.lichess, 'Ada');
    expect(picture(), [1, 2]);

    web.pages['https://lichess.org/api/user/Ada'] = '<html>Back soon</html>';
    await load(GameSite.lichess, 'Ada');
    expect(picture(), [1, 2]);
  });
}
