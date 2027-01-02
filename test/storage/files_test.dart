import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/files.dart';

import '../support/files.dart';

/// Answers the questions of the app like a user would.
class _Dialogs extends FileSelectorPlatform {
  /// Where to save. Null to cancel.
  String? place;

  /// What to open. Nothing to cancel.
  var chosen = <String>[];

  final suggested = <String?>[];
  List<XTypeGroup>? types;

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async {
    suggested.add(options.suggestedName);
    types = acceptedTypeGroups;
    return place == null ? null : FileSaveLocation(place!);
  }

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => chosen.isEmpty ? null : XFile(chosen.first);

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    types = acceptedTypeGroups;
    return chosen.map(XFile.new).toList();
  }
}

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);
  final separator = Platform.pathSeparator;
  late Directory folder;
  late _Dialogs dialogs;
  late ProviderContainer container;

  setUp(() {
    folder = useTemporaryFolder();
    final original = FileSelectorPlatform.instance;
    FileSelectorPlatform.instance = dialogs = _Dialogs();
    addTearDown(() => FileSelectorPlatform.instance = original);
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  void useSystem(TargetPlatform system) {
    debugDefaultTargetPlatformOverride = system;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  Set<String> names() => {
    for (final file in folder.listSync(recursive: true).whereType<File>())
      file.uri.pathSegments.last,
  };

  group('on a computer', () {
    setUp(() => useSystem(TargetPlatform.linux));

    Future<bool> saveAs(String? place) {
      dialogs.place = place == null ? null : '${folder.path}$separator$place';
      return container.read(saveFileProvider)('Anna - Bob.pgn', bytes);
    }

    test('a file is saved where the user wants it', () async {
      expect(await saveAs('mine.pgn'), isTrue);
      expect(File('${folder.path}/mine.pgn').readAsBytesSync(), bytes);
      expect(names(), {'mine.pgn'});
      expect(dialogs.suggested, ['Anna - Bob.pgn']);
      expect(dialogs.types!.single.extensions, ['pgn']);
    });

    test('a name without its end gets one', () async {
      expect(await saveAs('mine'), isTrue);
      expect(names(), {'mine.pgn'});
    });

    test('a dot in the name of the folder is no end', () async {
      Directory('${folder.path}/my.games').createSync();
      expect(await saveAs('my.games${separator}mine'), isTrue);
      expect(File('${folder.path}/my.games/mine.pgn').readAsBytesSync(), bytes);
    });

    test('the user may choose another end', () async {
      expect(await saveAs('mine.txt'), isTrue);
      expect(names(), {'mine.txt'});
    });

    test('nothing is saved when the user cancels', () async {
      expect(await saveAs(null), isFalse);
      expect(names(), isEmpty);
    });
  });

  for (final system in [TargetPlatform.android, TargetPlatform.iOS]) {
    group('on ${system.name}', () {
      const channel = MethodChannel('app.rooklab/files');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      setUp(() => useSystem(system));

      test('the system saves a file, and says whether it did', () async {
        final calls = <MethodCall>[];
        bool? answer;
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return answer;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        for (answer in [true, false, null]) {
          expect(await container.read(saveFileProvider)('Anna.pgn', bytes), answer ?? false);
          expect(calls.last.method, 'save');
          expect(calls.last.arguments, {'name': 'Anna.pgn', 'bytes': bytes});
        }
        expect(dialogs.suggested, isEmpty);
      });

      test('every file can be chosen, because the system does not know PGN', () async {
        expect(await container.read(choosePgnFilesProvider)(), isEmpty);
        expect(dialogs.types, isEmpty);
      });
    });
  }

  test('a file is opened, or none', () async {
    final open = container.read(openFileProvider);
    expect(await open(), isNull);
    final file = File('${folder.path}/backup')..writeAsBytesSync(bytes);
    dialogs.chosen = [file.path];
    expect(await open(), bytes);
  });

  for (final system in [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux]) {
    test('files with games are chosen on ${system.name}', () async {
      useSystem(system);
      final choose = container.read(choosePgnFilesProvider);
      expect(await choose(), isEmpty);
      expect(dialogs.types!.single.extensions, ['pgn', 'txt']);
      dialogs.chosen = [
        for (final name in ['one.pgn', 'two.txt'])
          (File('${folder.path}$separator$name')..writeAsStringSync(name)).path,
      ];
      final files = await choose();
      expect(files.map((it) => (it.name, String.fromCharCodes(it.bytes))), [
        ('one.pgn', 'one.pgn'),
        ('two.txt', 'two.txt'),
      ]);
    });
  }

  test('a Mac lets the app write the file that the user has chosen', () {
    // With "read-only" there, macOS does not even show the dialog.
    for (final build in ['DebugProfile', 'Release']) {
      expect(
        File('macos/Runner/$build.entitlements').readAsStringSync(),
        contains('<key>com.apple.security.files.user-selected.read-write</key>\n\t<true/>'),
        reason: build,
      );
    }
  });
}
