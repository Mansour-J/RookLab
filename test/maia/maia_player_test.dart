import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/maia/maia_player.dart';

import '../support/chess.dart';
import '../support/downloads.dart';

/// Has the real network once it was downloaded.
class _Downloads extends FakeDownloads {
  @override
  File? find(Download download) =>
      super.find(download) == null ? null : File('assets/maia/maia3-5m.bin');
}

void main() {
  late _Downloads downloads;
  late ProviderContainer container;
  setUp(() {
    downloads = _Downloads();
    container = ProviderContainer(overrides: [downloadStoreProvider.overrideWithValue(downloads)])
      // As the question on the screen does, which is there first.
      ..listen(wantedDownloadsProvider, (_, _) {})
      ..listen(maiaProvider, (_, _) {});
    addTearDown(container.dispose);
  });

  test('is downloaded when it is needed, and then plays like people', () async {
    final maia = container.read(maiaProvider.future);
    await pumpEventQueue();
    expect(container.read(wantedDownloadsProvider), {Download.maia});
    container.read(downloadsProvider.notifier).start(Download.maia);
    downloads.finish(Download.maia);
    final choose = await maia;
    // It plays by chance. But a strong player takes the queen so surely that no other move is left.
    final before = positionFrom('rnb1kbnr/ppp1pppp/8/3q4/8/2N5/PPPP1PPP/R1BQKBNR b KQkq - 1 3');
    expect(await choose([before, before.play(move('d5e4'))], rating: 2600), move('c3e4'));
  });

  test('fails if the user does not want to download it, and leaves it at that', () async {
    final maia = container.read(maiaProvider.future);
    final fails = expectLater(maia, throwsA(isA<MissingDownload>()));
    await pumpEventQueue();
    container.read(wantedDownloadsProvider.notifier).refuse({Download.maia});
    await fails;
    await pumpEventQueue();
    expect(container.read(wantedDownloadsProvider), isEmpty);
    expect(container.read(maiaProvider).error, isA<MissingDownload>());
  });
}
