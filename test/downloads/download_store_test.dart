import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/online/online_game.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);

  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('rooklab-downloads'));
  tearDown(() => folder.deleteSync(recursive: true));

  final content = List.generate(1000, (i) => i % 251);

  DownloadStore storeOf(
    List<int> expected,
    Stream<List<int>> Function() arriving, {
    String name = 'network.bin',
    String? member,
  }) => DownloadStore(
    folder,
    fetch: (_) => arriving(),
    sourceOf: (_) => (
      address: Uri.https('example.com', '/files/$name'),
      bytes: expected.length,
      sha256: '${sha256.convert(expected)}',
      member: member,
    ),
  );

  Stream<List<int>> inParts(List<int> bytes) =>
      Stream.fromIterable([bytes.sublist(0, 400), bytes.sublist(400)]);

  Matcher failsWith(DownloadProblem problem) =>
      throwsA(isA<DownloadException>().having((it) => it.problem, 'problem', problem));

  test('says how much has arrived, and then has the file until it is deleted', () async {
    final store = storeOf(content, () => inParts(content));
    expect(store.find(Download.maia), isNull);
    expect(await store.fetch(Download.maia).toList(), [400, 1000, 1000]);
    expect(store.find(Download.maia)!.readAsBytesSync(), content);
    expect(store.find(Download.stockfish), isNull);
    await store.delete(Download.maia);
    expect(store.find(Download.maia), isNull);
    expect(folder.listSync(), isEmpty);
  });

  for (final (name, arriving) in [
    ('another file', content.reversed.toList()),
    ('only a part', content.sublist(0, 900)),
    ('more than expected', [...content, 1]),
  ]) {
    test('does not accept $name', () async {
      final store = storeOf(content, () => inParts(arriving));
      await expectLater(
        store.fetch(Download.maia).drain<void>(),
        failsWith(DownloadProblem.wrongFile),
      );
      expect(store.find(Download.maia), isNull);
      expect(folder.listSync(), isEmpty);
    });
  }

  test('tells a missing connection from a site that does not work', () async {
    for (final (online, problem) in [
      (OnlineProblem.notConnected, DownloadProblem.notConnected),
      (OnlineProblem.siteFailed, DownloadProblem.siteFailed),
    ]) {
      final store = storeOf(content, () => Stream.error(OnlineException(online)));
      await expectLater(store.fetch(Download.maia).drain<void>(), failsWith(problem));
    }
  });

  test('leaves nothing behind when it is stopped', () async {
    final arriving = StreamController<List<int>>();
    addTearDown(arriving.close);
    final store = storeOf(content, () => arriving.stream);
    final started = Completer<void>();
    final download = store.fetch(Download.maia).listen((_) => started.complete());
    arriving.add(content.sublist(0, 500));
    await started.future;
    await download.cancel();
    expect(arriving.hasListener, isFalse);
    expect(folder.listSync(), isEmpty);
  });

  test('starting again does not lose the new download to the end of the old one', () async {
    var arriving = StreamController<List<int>>();
    addTearDown(() => arriving.close());
    final store = storeOf(content, () => arriving.stream);
    final container = ProviderContainer(
      overrides: [downloadStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    final downloads = container.read(downloadsProvider.notifier);
    DownloadStatus status() => container.read(downloadsProvider)[Download.maia]!;
    Future<void> until(bool Function(DownloadStatus) isSo) async {
      while (!isSo(status())) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    downloads.start(Download.maia);
    arriving.add(content.sublist(0, 500));
    await until((it) => it is Downloading && it.received == 500);
    for (var i = 0; i < 2; i++) {
      downloads.cancel(Download.maia);
      expect(status(), isA<NotDownloaded>());
      unawaited(arriving.close());
      arriving = StreamController<List<int>>()..add(content);
      unawaited(arriving.close());
      downloads.start(Download.maia);
    }
    await until((it) => it is! Downloading);
    expect((status() as Downloaded).file.readAsBytesSync(), content);

    // The same after deleting it.
    arriving = StreamController<List<int>>()..add(content);
    unawaited(arriving.close());
    unawaited(downloads.clear(Download.maia));
    downloads.start(Download.maia);
    await until((it) => it is! Downloading);
    expect((status() as Downloaded).file.readAsBytesSync(), content);
  });

  test('unpacks an archive', () async {
    final program = File('${folder.path}/stockfish/program')
      ..createSync(recursive: true)
      ..writeAsBytesSync(content);
    final tar = Platform.isWindows
        ? '${Platform.environment['SystemRoot']}\\System32\\tar.exe'
        : 'tar';
    // The tar of Windows chooses the format by the name.
    const name = 'engine.tar.gz';
    final made = Process.runSync(tar, ['-czf', name, 'stockfish'], workingDirectory: folder.path);
    expect(made.exitCode, 0, reason: '${made.stderr}');
    final archive = File('${folder.path}/$name');
    final bytes = archive.readAsBytesSync();
    archive.deleteSync();
    program.parent.deleteSync(recursive: true);

    final store = storeOf(
      bytes,
      () => Stream.value(bytes),
      name: name,
      member: 'stockfish/program',
    );
    await store.fetch(Download.stockfish).drain<void>();
    final file = store.find(Download.stockfish)!;
    expect(file.readAsBytesSync(), content);
    // The archive itself is gone.
    expect(file.parent.parent.listSync(), hasLength(1));

    final other = storeOf(bytes, () => Stream.value(bytes), name: name, member: 'stockfish/other');
    await expectLater(
      other.fetch(Download.maia).drain<void>(),
      failsWith(DownloadProblem.wrongFile),
    );
  });

  test('removes old versions and unfinished downloads when the app starts', () async {
    PathProviderPlatform.instance = _Paths(folder.path);
    for (final name in ['stockfish-18', 'maia3-5m.unfinished', Download.maia.folder]) {
      Directory('${folder.path}/downloads/$name').createSync(recursive: true);
    }
    await DownloadStore.open();
    final left = Directory('${folder.path}/downloads').listSync();
    expect(left.single.path, endsWith(Download.maia.folder));
  });

  test('the engine and Maia come from fixed versions, over a safe connection', () {
    for (final abi in [Abi.windowsX64, Abi.windowsArm64, Abi.linuxX64, Abi.linuxArm64]) {
      final source = sourceOf(Download.stockfish, abi)!;
      expect(source.address.scheme, 'https');
      expect(source.address.path, contains('/sf_$stockfishVersion/'));
      expect(source.sha256, hasLength(64));
    }
    expect(sourceOf(Download.stockfish, Abi.androidArm64), isNull);
    // The file of the tests is the one that users get.
    final maia = File('assets/maia/maia3-5m.bin').readAsBytesSync();
    final source = sourceOf(Download.maia, Abi.androidArm64)!;
    expect(source.address.scheme, 'https');
    expect(maia, hasLength(source.bytes));
    expect('${sha256.convert(maia)}', source.sha256);
  });
}
