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

/// A folder with something in it that is in use, until somebody has tried to delete it this many [times].
class _FolderInUse extends Fake implements Directory {
  _FolderInUse(this.path, {this.times = 1 << 30});

  @override
  final String path;

  int times;

  @override
  Uri get uri => Uri.directory(path);

  @override
  bool existsSync() => times >= 0;

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    if (times-- > 0) throw FileSystemException('In use', path);
    return this;
  }
}

/// The folder of all downloads, with something [more] in it.
class _FolderWith extends Fake implements Directory {
  _FolderWith(this._folder, this.more);

  final Directory _folder;
  final Directory more;

  @override
  String get path => _folder.path;

  @override
  bool existsSync() => true;

  @override
  List<FileSystemEntity> listSync({bool recursive = false, bool followLinks = true}) => [
    ..._folder.listSync(),
    more,
  ];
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
    int? unpackedBytes,
  }) => DownloadStore(
    folder,
    fetch: (_) => arriving(),
    sourceOf: (_) => (
      address: Uri.https('example.com', '/files/$name'),
      bytes: expected.length,
      sha256: '${sha256.convert(expected)}',
      member: member,
      unpackedBytes: unpackedBytes,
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

  test('says when there is no room, or when it cannot be written for another reason', () async {
    for (final (code, problem) in [
      (Platform.isWindows ? 112 : 28, DownloadProblem.noRoom),
      // The file is read-only.
      (Platform.isWindows ? 19 : 30, DownloadProblem.notSaved),
    ]) {
      final error = FileSystemException('Cannot write', '', OSError('', code));
      final store = storeOf(content, () => Stream.error(error));
      await expectLater(store.fetch(Download.maia).drain<void>(), failsWith(problem));
      expect(folder.listSync(), isEmpty);
    }
    // Something is where the folder should be.
    File('${folder.path}/${Download.maia.folder}.unfinished').createSync();
    await expectLater(
      storeOf(content, () => inParts(content)).fetch(Download.maia).drain<void>(),
      failsWith(DownloadProblem.notSaved),
    );
  });

  test('says how large something is, if there is a file for this device', () {
    expect(storeOf(content, () => inParts(content)).sizeOf(Download.maia), content.length);
    final nothing = DownloadStore(folder, sourceOf: (_) => null);
    expect(nothing.sizeOf(Download.maia), isNull);
    expect(nothing.find(Download.maia), isNull);
  });

  group('deleting', () {
    Future<void> delete(_FolderInUse folder) => IOOverrides.runZoned(
      () => storeOf(content, () => inParts(content)).delete(Download.maia),
      createDirectory: (_) => folder,
    );

    testWidgets('waits for a program to end', (tester) async {
      final inUse = _FolderInUse('maia', times: 3);
      var isDone = false;
      delete(inUse).then((_) => isDone = true).ignore();
      await tester.pump(const Duration(milliseconds: 500));
      expect(isDone, isFalse);
      await tester.pump(const Duration(milliseconds: 500));
      expect(isDone, isTrue);
      expect(inUse.existsSync(), isFalse);
    });

    testWidgets('gives up after some seconds', (tester) async {
      Object? error;
      delete(_FolderInUse('maia'))
          .then(
            (_) {},
            onError: (Object it) {
              error = it;
            },
          )
          .ignore();
      await tester.pump(const Duration(seconds: 1));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 10));
      expect((error! as DownloadException).problem, DownloadProblem.notSaved);
    });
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
    final first = StreamController<List<int>>();
    addTearDown(first.close);
    final store = storeOf(
      content,
      () => first.hasListener || first.isClosed ? Stream.value(content) : first.stream,
    );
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
    first.add(content.sublist(0, 500));
    await until((it) => it is Downloading && it.received == 500);
    for (var i = 0; i < 2; i++) {
      downloads.cancel(Download.maia);
      expect(status(), isA<NotDownloaded>());
      downloads.start(Download.maia);
    }
    // The connection of the first one stands still, so it has not ended yet.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(status(), isA<Downloading>().having((it) => it.received, 'received', 0));
    unawaited(first.close());
    await until((it) => it is! Downloading);
    expect((status() as Downloaded).file.readAsBytesSync(), content);

    // The same after deleting it.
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

  group('a file that is only compressed', () {
    final packed = gzip.encode(content);
    DownloadStore packedStore(List<int> arriving, {int? unpackedBytes}) => storeOf(
      packed,
      () => Stream.fromIterable([arriving.sublist(0, 20), arriving.sublist(20)]),
      name: 'puzzles.db.gz',
      member: 'puzzles.db',
      unpackedBytes: unpackedBytes ?? content.length,
    );

    test('is unpacked while it arrives', () async {
      final store = packedStore(packed);
      expect((await store.fetch(Download.puzzles100k).toList()).last, packed.length);
      final file = store.find(Download.puzzles100k)!;
      expect(file.readAsBytesSync(), content);
      expect(file.parent.listSync(), hasLength(1));
      expect(store.unpackedSizeOf(Download.puzzles100k), content.length);
    });

    for (final (name, arriving, unpackedBytes) in [
      ('is not compressed', List.filled(gzip.encode(content).length, 7), null),
      ('ends too soon', packed.sublist(0, packed.length - 30), null),
      ('gets larger than it should', packed, content.length - 1),
      ('gets smaller than it should', packed, content.length + 1),
    ]) {
      test('is not accepted if it $name', () async {
        final store = packedStore(arriving, unpackedBytes: unpackedBytes);
        await expectLater(
          store.fetch(Download.puzzles100k).drain<void>(),
          failsWith(DownloadProblem.wrongFile),
        );
        expect(store.find(Download.puzzles100k), isNull);
        expect(folder.listSync(), isEmpty);
      });
    }
  });

  group('an older version', () {
    File older(String date) =>
        File('${folder.path}/${Download.puzzles100k.olderFolders}$date/puzzles.db')
          ..createSync(recursive: true)
          ..writeAsStringSync(date);

    DownloadStore store(List<int> arriving) => storeOf(
      gzip.encode(content),
      () => Stream.value(arriving),
      name: 'puzzles.db.gz',
      member: 'puzzles.db',
      unpackedBytes: content.length,
    );

    Future<DownloadStatus> update(List<int> arriving) async {
      final container = ProviderContainer(
        overrides: [downloadStoreProvider.overrideWithValue(store(arriving))],
      );
      addTearDown(container.dispose);
      DownloadStatus status() => container.read(downloadsProvider)[Download.puzzles100k]!;
      final before = status() as Downloaded;
      expect(before.isOlder, isTrue);
      container.read(downloadsProvider.notifier).start(Download.puzzles100k);
      expect(status(), isA<Downloading>());
      // It is still of use in the meantime.
      expect(container.read(isReadyProvider(Download.puzzles100k)), isTrue);
      expect(container.read(downloadedFileProvider(Download.puzzles100k))!.path, before.file.path);
      while (status() is Downloading) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      return status();
    }

    test('is used until the newer one is there', () async {
      older('2025-01');
      older('2025-06');
      expect(store([]).findOlder(Download.puzzles100k)!.readAsStringSync(), '2025-06');
      final after = await update(gzip.encode(content)) as Downloaded;
      expect(after.isOlder, isFalse);
      expect(after.file.readAsBytesSync(), content);
      expect(folder.listSync(), hasLength(1));
    });

    test('stays if the newer one does not arrive', () async {
      older('2025-06');
      final after = await update([1, 2, 3]) as Downloaded;
      expect(after.isOlder, isTrue);
      expect(after.problem, DownloadProblem.wrongFile);
      expect(after.file.readAsStringSync(), '2025-06');
    });

    test('that is still being read does not keep the newer one away', () async {
      final packed = gzip.encode(content);
      final inUse = _FolderInUse('${folder.path}/${Download.puzzles100k.olderFolders}2025-06');
      final store = DownloadStore(
        _FolderWith(folder, inUse),
        fetch: (_) => Stream.value(packed),
        sourceOf: (_) => (
          address: Uri.https('example.com', '/files/puzzles.db.gz'),
          bytes: packed.length,
          sha256: '${sha256.convert(packed)}',
          member: 'puzzles.db',
          unpackedBytes: content.length,
        ),
      );
      await store.fetch(Download.puzzles100k).drain<void>();
      expect(store.find(Download.puzzles100k)!.readAsBytesSync(), content);
      expect(inUse.existsSync(), isTrue);
    });

    test('can be deleted, and does not belong to the others', () async {
      older('2025-06');
      expect(store([]).findOlder(Download.puzzles1m), isNull);
      await store([]).delete(Download.puzzles100k);
      expect(folder.listSync(), isEmpty);
    });
  });

  test('removes old versions and unfinished downloads when the app starts', () async {
    PathProviderPlatform.instance = _Paths(folder.path);
    for (final name in ['stockfish-18', 'maia3-5m.unfinished', Download.maia.folder]) {
      Directory('${folder.path}/downloads/$name').createSync(recursive: true);
    }
    // An older collection of puzzles can still be used.
    for (final date in ['2025-01', '2025-06']) {
      File('${folder.path}/downloads/${Download.puzzles1m.olderFolders}$date/puzzles.db')
          .createSync(recursive: true);
    }
    await DownloadStore.open();
    final left = Directory('${folder.path}/downloads').listSync();
    expect(left.map((it) => it.uri.pathSegments.reversed.skip(1).first).toSet(), {
      Download.maia.folder,
      '${Download.puzzles1m.olderFolders}2025-06',
    });
  });

  test(
    'knows what was on its way when the app was closed, until the user starts it again',
    () async {
      PathProviderPlatform.instance = _Paths(folder.path);
      Directory('${folder.path}/downloads/${Download.puzzles1m.folder}.unfinished')
          .createSync(recursive: true);
      final container = ProviderContainer(
        overrides: [downloadStoreProvider.overrideWithValue(await DownloadStore.open())],
      );
      addTearDown(container.dispose);
      DownloadProblem? problemOf(Download download) =>
          (container.read(downloadsProvider)[download]! as NotDownloaded).problem;
      expect(problemOf(Download.puzzles1m), DownloadProblem.appClosed);
      expect(problemOf(Download.puzzlesAll), isNull);
      container.read(downloadsProvider.notifier).forgetProblems([Download.puzzles1m]);
      expect(problemOf(Download.puzzles1m), isNull);
      // That was the last time. This time, nothing was on its way.
      expect((await DownloadStore.open()).wasCutOff(Download.puzzles1m), isFalse);
    },
  );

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
