// Replaces the files of a stand-in for the app, in real folders and with the real tar.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/file_swap.dart';
import 'package:rooklab/updates/folder_installer.dart';
import 'package:rooklab/updates/package_files.dart';
import 'package:rooklab/updates/update_installer.dart';

const _package = 'RookLab-test.tar.gz';
final _program = Platform.isWindows ? 'rooklab.exe' : 'rooklab';

/// What the old version has, and the user has put there.
final _before = {
  _program: 'old program',
  'data/app.so': 'old code',
  'data/flutter_assets/gone.txt': 'only in the old version',
  'my games/ünïcode ♞.pgn': '1. e4',
  'data/mine.txt': 'also of the user',
};

final _new = {
  _program: 'new program',
  'data/app.so': 'new code',
  'data/flutter_assets/fresh/added.txt': 'only in the new version',
  'extra.dll': 'new library',
};

final _after = {..._before, ..._new};

/// An archive like ours, or a worse one. A value is the content of a file, or the header's kind and target
/// of a link.
List<int> _archive(Map<String, Object> entries) {
  final out = BytesBuilder();
  for (final MapEntry(key: name, :value) in entries.entries) {
    final (kind, target) = value is (String, String) ? value : ('0', '');
    final content = value is String ? value.codeUnits : const <int>[];
    final header = Uint8List(512);
    void write(int at, String text) => header.setAll(at, text.codeUnits);
    write(0, name);
    write(100, '0000755\u00000000000\u00000000000\u0000');
    write(124, '${content.length.toRadixString(8).padLeft(11, '0')}\u000000000000000\u0000');
    write(148, '        ');
    write(156, kind);
    write(157, target);
    write(257, 'ustar\u000000');
    final sum = header.fold(0, (sum, byte) => sum + byte);
    write(148, '${sum.toRadixString(8).padLeft(6, '0')}\u0000 ');
    out
      ..add(header)
      ..add(content)
      ..add(Uint8List(-content.length % 512));
  }
  out.add(Uint8List(1024));
  return gzip.encode(out.takeBytes());
}

Map<String, Object> _inFolder(Map<String, String> files) => {
  for (final MapEntry(key: name, :value) in files.entries) '$packageRoot/$name': value,
};

/// A program that runs until it is stopped.
Future<Process> _runs(File _) => Platform.isWindows
    ? Process.start('ping', ['-n', '60', '127.0.0.1'])
    : Process.start('sleep', ['60']);

Future<Process> _crashes(File _) => Platform.isWindows
    ? Process.start('cmd', ['/c', 'exit 3'])
    : Process.start('sh', ['-c', 'exit 3']);

void main() {
  late Directory temporary;
  late Directory app;
  late File lock;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('rooklab-update');
    lock = File('${temporary.path}/cache/open');
  });
  tearDown(() => temporary.deleteSync(recursive: true));

  void makeApp([String name = 'RookLab']) {
    app = Directory('${temporary.path}/$name')..createSync(recursive: true);
    for (final MapEntry(key: file, :value) in _before.entries) {
      File('${app.path}/$file')
        ..createSync(recursive: true)
        ..writeAsStringSync(value);
    }
  }

  Map<String, String> filesOf(Directory folder) => {
    for (final file in folder.listSync(recursive: true).whereType<File>())
      file.path.substring(folder.path.length + 1).replaceAll(r'\', '/'): file.readAsStringSync(),
  };

  final open = <FolderInstaller>[];

  FolderInstaller installerOf({
    Future<Process> Function(File program)? launch,
    void Function()? leave,
    String? package = _package,
    bool isDevelopment = false,
    Map<String, String> environment = const {},
    File? program,
  }) {
    final installer = FolderInstaller(
      program: program ?? File('${app.path}/$_program'),
      package: package,
      lock: lock,
      isDevelopment: isDevelopment,
      environment: environment,
      launch: launch ?? (_) => throw StateError('Started without a reason'),
      leave: leave ?? () => throw StateError('Ended without a reason'),
      patience: const Duration(seconds: 2),
    );
    open.add(installer);
    return installer;
  }

  tearDown(() async {
    for (final installer in open) {
      await installer.close();
    }
    open.clear();
  });

  Future<void> prepare(FolderInstaller installer, [Map<String, Object>? entries]) async {
    final file = await installer.placeFor(_package);
    await file.writeAsBytes(_archive(entries ?? _inFolder(_new)));
    await installer.prepare(file, const Version(9, 0, 0));
  }

  Matcher failsWith(UpdateProblem problem) =>
      throwsA(isA<UpdateException>().having((it) => it.problem, 'problem', problem));

  /// Starts the new version, which says that everything is all right.
  Future<Process> startNext(File program) async {
    final process = await _runs(program);
    addTearDown(process.kill);
    final next = installerOf();
    await next.start();
    await next.confirm();
    return process;
  }

  /// The new version deletes the old files while it goes on.
  Future<void> tidiedUp() async {
    for (var i = 0; i < 50 && Directory('${app.path}/rooklab-update').existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  for (final name in [
    'RookLab',
    "Program 'quoted' & %TEMP% \$HOME; (x86)",
    'Schach ♞ żółć 国際',
    '-rf ^ !x! `whoami`',
  ]) {
    test('replaces the app in the folder $name, and nothing else', () async {
      makeApp(name);
      var hasLeft = false;
      final installer = installerOf(launch: startNext, leave: () => hasLeft = true);
      await installer.start();
      expect(await installer.plan(), (package: _package, byHand: null));
      expect(filesOf(app), _before);
      await prepare(installer);
      // Everything is still as it was, apart from our own folder.
      expect(filesOf(app), containsPair(_program, 'old program'));
      await installer.install();
      expect(hasLeft, isTrue);
      await tidiedUp();
      expect(filesOf(app), _after);
    });
  }

  for (final (name, launch) in [
    ('ends at once', _crashes),
    ('does not say that it works', _runs),
    ('cannot be started', (File _) => Process.start('${temporary.path}/nothing', const [])),
  ]) {
    test('puts the old version back if the new one $name', () async {
      makeApp();
      final installer = installerOf(launch: launch);
      await installer.start();
      await prepare(installer);
      await expectLater(installer.install(), failsWith(UpdateProblem.notStarted));
      expect(Directory('${app.path}/data/flutter_assets/fresh').existsSync(), isFalse);
      // The next start tidies up.
      await installer.close();
      await installerOf().start();
      expect(filesOf(app), _before);
    });
  }

  test('puts the old version back if the new one is no program', () async {
    makeApp();
    // Starts it as the app does, and not like the other tests.
    final installer = FolderInstaller(
      program: File('${app.path}/$_program'),
      package: _package,
      lock: lock,
      isDevelopment: false,
      environment: const {},
      leave: () => throw StateError('Ended without a reason'),
      patience: const Duration(seconds: 2),
    );
    open.add(installer);
    await prepare(installer, _inFolder({..._new, _program: 'exit 3'}));
    await expectLater(installer.install(), failsWith(UpdateProblem.notStarted));
    await FileSwap(app).clear();
    expect(filesOf(app), _before);
  });

  test('says if not everything could be put back, and does so at the next start', () async {
    makeApp();
    final obstacle = File('${app.path}/data/app.so/something');
    final installer = installerOf(
      launch: (program) {
        obstacle.parent.deleteSync(recursive: true);
        obstacle.createSync(recursive: true);
        return _crashes(program);
      },
    );
    await prepare(installer);
    await expectLater(installer.install(), failsWith(UpdateProblem.broken));
    expect(File('${app.path}/$_program').readAsStringSync(), 'old program');
    obstacle.parent.deleteSync(recursive: true);
    await installer.close();

    final started = <String>[];
    await installerOf(
      launch: (program) {
        started.add(program.readAsStringSync());
        return _crashes(program);
      },
      leave: () => started.add('end'),
    ).start();
    expect(started, ['old program', 'end']);
    expect(filesOf(app), _before);
  });

  test('touches nothing if the list of files is damaged', () async {
    makeApp();
    await prepare(installerOf());
    final list = File('${app.path}/rooklab-update/files')..writeAsBytesSync([0xC3, 0x28, 0xFF]);
    await installerOf().start();
    expect(list.existsSync(), isTrue);
    Directory('${app.path}/rooklab-update').deleteSync(recursive: true);
    expect(filesOf(app), _before);
  });

  test('knows what has happened as long as old files cannot be deleted', () async {
    makeApp();
    await prepare(installerOf());
    final swap = FileSwap(app);
    await swap.replace(_new.keys.toList());
    final old = Directory('${swap.work.path}/old');
    // As on Windows, where the old version may still be running.
    final isClear = await IOOverrides.runZoned(
      swap.clear,
      createDirectory: (path) => path == old.path ? _DirectoryInUse() : _realDirectory(path),
    );
    expect(isClear, isFalse);
    expect(swap.isReplaced, isTrue);
    expect(await swap.clear(), isTrue);
    expect(filesOf(app), _after);
  });

  test('puts everything back if one file cannot be replaced', () async {
    makeApp();
    // Nothing can take the place of a folder that is not empty.
    File('${app.path}/extra.dll/of the user').createSync(recursive: true);
    final before = filesOf(app);
    final swap = FileSwap(app);
    final installer = installerOf();
    await prepare(installer);
    await expectLater(installer.install(), failsWith(UpdateProblem.notReplaced));
    await swap.clear();
    expect(filesOf(app), before);
  });

  test('can be tried again after it has failed', () async {
    makeApp();
    var launch = _crashes;
    var hasLeft = false;
    final installer = installerOf(launch: (it) => launch(it), leave: () => hasLeft = true);
    await prepare(installer);
    await expectLater(installer.install(), failsWith(UpdateProblem.notStarted));
    launch = startNext;
    await installer.install();
    expect(hasLeft, isTrue);
    await tidiedUp();
    expect(filesOf(app), _after);
  });

  test('the next update does not delete old files that could not be put back', () async {
    makeApp();
    final obstacle = File('${app.path}/data/app.so/something');
    final installer = installerOf(
      launch: (program) {
        obstacle.parent.deleteSync(recursive: true);
        obstacle.createSync(recursive: true);
        return _crashes(program);
      },
    );
    await prepare(installer);
    await expectLater(installer.install(), failsWith(UpdateProblem.broken));
    // They are the only ones, and the app may look for an update before the next start, or even try one.
    expect(await installer.plan(), (package: _package, byHand: null));
    await expectLater(installer.placeFor(_package), failsWith(UpdateProblem.broken));
    obstacle.parent.deleteSync(recursive: true);
    await installer.placeFor(_package);
    expect(filesOf(app), _before);
  });

  test('looking for an update does not disturb a window that is downloading it', () async {
    makeApp();
    final file = await installerOf().placeFor(_package);
    await file.writeAsString('half of it');
    expect(await installerOf().plan(), (package: _package, byHand: null));
    expect(filesOf(Directory('${app.path}/rooklab-update')), {_package: 'half of it'});
  });

  test('the next update does not undo one that has worked', () async {
    makeApp();
    final installer = installerOf();
    await prepare(installer);
    // The new version runs, and could not delete the old files yet.
    await FileSwap(app).replace(_new.keys.toList());
    // The old one has ended. On Windows it would count as another window otherwise.
    await installer.close();
    await installerOf().placeFor(_package);
    expect(filesOf(app), _after);
  });

  // The computer can be turned off at any time.
  for (var moved = 0; moved <= _new.length; moved++) {
    test('goes back to the old version if it stopped after $moved files', () async {
      makeApp();
      await prepare(installerOf());
      final files = _new.keys.toList();
      await _replaceSome(FileSwap(app), files, moved);
      for (final installer in open) {
        await installer.close();
      }
      final started = <String>[];
      final installer = installerOf(
        launch: (program) {
          started.add(program.readAsStringSync());
          return _crashes(program);
        },
        leave: () => started.add('end'),
      );
      await installer.start();
      expect(started, ['old program', 'end']);
      expect(filesOf(app), _before);
    });
  }

  test('does not lose an old file when a new one has disappeared', () async {
    makeApp();
    final installer = installerOf();
    await prepare(installer);
    // As virus scanners do.
    File('${app.path}/rooklab-update/new/RookLab/data/app.so').deleteSync();
    await expectLater(installer.install(), failsWith(UpdateProblem.notReplaced));
    await FileSwap(app).clear();
    expect(filesOf(app), _before);
  });

  test('forgets a version that was never installed', () async {
    makeApp();
    final installer = installerOf();
    await prepare(installer);
    await installer.close();
    final next = installerOf();
    await next.start();
    await next.confirm();
    expect(filesOf(app), _before);
  });

  group('refuses a package with', () {
    for (final (name, entries) in <(String, Map<String, Object>)>[
      ('a file above the folder', {'../evil.txt': 'x'}),
      ('a hidden way up', {'RookLab/data/../../../evil.txt': 'x'}),
      ('an absolute path', {'/tmp/evil.txt': 'x'}),
      ('a drive', {r'C:\evil.txt': 'x'}),
      ('a stream', {'RookLab/data:evil': 'x'}),
      ('another folder', {'evil/x': 'x'}),
      ('a link to the outside', {'RookLab/link': ('2', '../../..')}),
      ('a link in the way', {'RookLab/link': ('2', '/'), 'RookLab/link/evil.txt': 'x'}),
      ('a hard link', {'RookLab/link': ('1', 'RookLab/data/app.so')}),
      ('a pipe', {'RookLab/pipe': ('6', '')}),
      ('a line break in a name', {'RookLab/a\n-b': 'x'}),
    ]) {
      test(name, () async {
        makeApp();
        final installer = installerOf();
        final before = filesOf(temporary);
        await expectLater(
          prepare(installer, {..._inFolder(_new), ...entries}),
          failsWith(UpdateProblem.wrongFile),
        );
        // It was not even unpacked.
        expect(Directory('${app.path}/rooklab-update/new').existsSync(), isFalse);
        await FileSwap(app).clear();
        expect(filesOf(temporary)..removeWhere((name, _) => name.startsWith('cache')), before);
      });
    }

    test('no program', () async {
      makeApp();
      await expectLater(
        prepare(installerOf(), {'RookLab/readme.txt': 'x'}),
        failsWith(UpdateProblem.wrongFile),
      );
    });

    test('nothing that can be unpacked', () async {
      makeApp();
      final installer = installerOf();
      final file = await installer.placeFor(_package);
      await file.writeAsString('This is no archive');
      await expectLater(
        installer.prepare(file, const Version(9, 0, 0)),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  test('safe names', () {
    expect(isSafeName('RookLab/'), isTrue);
    expect(isSafeName('RookLab/data/flutter_assets/packages/a-b/2.0x/a@b.png'), isTrue);
    for (final name in ['', '/', 'RookLab//x', 'RookLab/./x', 'RookLab/x.', 'RookLab/x ', 'x']) {
      expect(isSafeName(name), isFalse, reason: name);
    }
  });

  group('leaves it to the user', () {
    Future<ByHand?> reasonOf(FolderInstaller installer) async => (await installer.plan()).byHand;

    test('if the app was built here', () async {
      makeApp();
      expect(await reasonOf(installerOf(isDevelopment: true)), ByHand.development);
      makeApp('build/${Platform.isWindows ? 'windows' : 'linux'}/x64/runner/Release');
      expect(await reasonOf(installerOf()), ByHand.development);
    });

    test('if there is no package', () async {
      makeApp();
      expect(await reasonOf(installerOf(package: null)), ByHand.noPackage);
    });

    test('if something else manages the app', () async {
      makeApp();
      for (final path
          in Platform.isWindows
              ? [
                  r'C:\Users\x\scoop\apps\rooklab\current\rooklab.exe',
                  r'C:\ProgramData\chocolatey\lib\rooklab\rooklab.exe',
                  r'C:\Users\x\AppData\Local\Microsoft\WinGet\Packages\RookLab\rooklab.exe',
                  r'C:\Program Files\WindowsApps\RookLab\rooklab.exe',
                ]
              : ['/usr/lib/rooklab/rooklab', '/nix/store/x/rooklab', '/snap/rooklab/1/rooklab']) {
        expect(await reasonOf(installerOf(program: File(path))), ByHand.store, reason: path);
      }
      if (!Platform.isWindows) {
        expect(await reasonOf(installerOf(environment: {'FLATPAK_ID': 'x'})), ByHand.store);
      }
    });

    test('if the folder cannot be written', () async {
      makeApp();
      // A file in the way has the same effect as a missing permission.
      File('${app.path}/rooklab-update').writeAsStringSync('');
      expect(await reasonOf(installerOf()), ByHand.folder);
    });
  });

  test('notices another window', () async {
    makeApp();
    // Locks count for a whole process on Linux and macOS, so the other window has to be one.
    final script = File('${temporary.path}/lock.dart')
      ..writeAsStringSync('''
import 'dart:io';
void main(List<String> arguments) {
  File(arguments.single).openSync(mode: FileMode.append).lockSync(FileLock.shared);
  stdout.writeln('locked');
  stdin.readLineSync();
}
''');
    final installer = installerOf(launch: _crashes);
    await installer.start();
    await prepare(installer);
    final dart = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart';
    final other = await Process.start(dart, [script.path, lock.path]);
    await other.stdout.first;
    await expectLater(installer.install(), failsWith(UpdateProblem.otherWindow));
    await expectLater(installer.placeFor(_package), failsWith(UpdateProblem.otherWindow));
    other.stdin.writeln();
    await other.exitCode;
    await expectLater(installer.install(), failsWith(UpdateProblem.notStarted));
  });
}

class _DirectoryInUse extends Fake implements Directory {
  @override
  bool existsSync() => true;

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      throw const FileSystemException('In use');
}

Directory _realDirectory(String path) => Zone.root.run(() => Directory(path));

/// Does the first [count] steps of a swap, as if the computer was turned off then.
Future<void> _replaceSome(FileSwap swap, List<String> files, int count) async {
  final next = '${swap.work.path}/new/$packageRoot';
  final missing = count == files.length ? null : File('$next/${files[count]}');
  final content = missing?.readAsStringSync();
  missing?.deleteSync();
  try {
    await swap.replace(files);
    File('${swap.work.path}/replaced').deleteSync();
  } on FileSystemException {
    missing!.writeAsStringSync(content!);
  }
}
