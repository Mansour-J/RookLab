import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_progress.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/l10n/app_localizations.dart';

import '../support/downloads.dart';

/// Cannot delete anything.
class _StuckDownloads extends FakeDownloads {
  _StuckDownloads(super.existing);

  @override
  Future<void> delete(Download download) async =>
      throw const DownloadException(DownloadProblem.notSaved);
}

void main() {
  ProviderContainer open(FakeDownloads store) {
    final container = ProviderContainer(
      overrides: [downloadStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('what is there or on its way is not downloaded again', () {
    final store = FakeDownloads({Download.maia});
    final container = open(store);
    final downloads = container.read(downloadsProvider.notifier)..start(Download.maia);
    expect(store.running, isEmpty);
    expect(container.read(isReadyProvider(Download.maia)), isTrue);
    downloads.start(Download.stockfish);
    store.receive(Download.stockfish, 100);
    downloads.start(Download.stockfish);
    expect(store.running, {Download.stockfish});
  });

  test('what cannot be deleted can still be used', () async {
    final container = open(_StuckDownloads({Download.maia}));
    await container.read(downloadsProvider.notifier).clear(Download.maia);
    expect(container.read(isReadyProvider(Download.maia)), isTrue);
  });

  test('whoever waits hears that it is there, or that the user said no', () async {
    final store = FakeDownloads();
    final container = open(store)..listen(wantedDownloadsProvider, (_, _) {});
    final wanted = container.read(wantedDownloadsProvider.notifier);
    final maia = expectLater(wanted.ask(Download.maia), completes);
    final stockfish = expectLater(
      wanted.ask(Download.stockfish),
      throwsA(
        isA<MissingDownload>()
            .having((it) => it.download, 'download', Download.stockfish)
            .having((it) => '$it', 'text', contains('Stockfish')),
      ),
    );
    await pumpEventQueue();
    expect(container.read(wantedDownloadsProvider), {Download.maia, Download.stockfish});
    container.read(downloadsProvider.notifier).start(Download.maia);
    store.finish(Download.maia);
    await maia;
    expect(container.read(wantedDownloadsProvider), {Download.stockfish});
    wanted.refuse({Download.stockfish});
    await stockfish;
    expect(container.read(wantedDownloadsProvider), isEmpty);
  });

  testWidgets('says why a newer version did not arrive, and keeps the older one', (tester) async {
    const collection = Download.puzzles1m;
    final store = FakeDownloads()..older.add(collection);
    final container = open(store);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DownloadProgress(collection),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('There is a newer version'), findsOneWidget);
    container.read(downloadsProvider.notifier).start(collection);
    store.fail(collection, DownloadProblem.notSaved);
    await tester.pumpAndSettle();
    expect(find.text('The file could not be saved. Try again.'), findsOneWidget);
    expect(container.read(isReadyProvider(collection)), isTrue);
  });
}
