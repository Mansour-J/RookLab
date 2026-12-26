import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/open_page.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:rooklab/updates/updates.dart';

/// The packages of our releases.
const packageNames = [
  'RookLab-android-arm32.apk',
  'RookLab-android-arm64.apk',
  'RookLab-android.apk',
  'RookLab-linux-x64.tar.gz',
  'RookLab-macos.zip',
  'RookLab-windows-x64.zip',
];

const releaseNotes = '''

### Added

- **Updates** in the app itself. Go to `Settings` and see
  [the documentation](https://example.com/docs)
- A new board

If you update from an older version, nothing changes.
''';

String addressOf(String version, String name) =>
    'https://github.com/Mansour-J/RookLab/releases/download/v$version/$name';

/// What GitHub answers. Every package is [content].
Map<String, Object?> releaseJson(
  String version, {
  List<int> content = const [1, 2, 3],
  List<String> packages = packageNames,
  int? bytes,
  String notes = releaseNotes,
}) => {
  'tag_name': 'v$version',
  'draft': false,
  'prerelease': false,
  'body': notes,
  'assets': [
    for (final name in [...packages, checksumsName])
      {
        'name': name,
        'state': 'uploaded',
        'size': bytes ?? content.length,
        'digest': name == checksumsName ? null : 'sha256:${sha256.convert(content)}',
        'browser_download_url': addressOf(version, name),
      },
  ],
};

/// GitHub, for a test. The internet of the app only knows what is put in here.
Map<String, String> releasePages(
  String version, {
  List<int> content = const [1, 2, 3],
  List<String> packages = packageNames,
  int? bytes,
  String notes = releaseNotes,
}) => {
  '$latestReleaseAddress': jsonEncode(
    releaseJson(version, content: content, packages: packages, bytes: bytes, notes: notes),
  ),
  addressOf(version, checksumsName): [
    for (final name in packages) '${sha256.convert(content)}  $name',
  ].join('\n'),
};

/// Installs nothing, and remembers what it was asked.
class FakeInstaller implements UpdateInstaller {
  FakeInstaller({this.restarts = true, this.byHand});

  @override
  bool restarts;

  ByHand? byHand;

  /// Answers the next question to install something.
  Completer<bool> installing = Completer();

  /// Answers the next question to prepare something.
  Completer<void> preparing = Completer()..complete();

  final asked = <String>[];

  @override
  Future<void> start() async => asked.add('start');

  @override
  Future<void> confirm() async => asked.add('confirm');

  @override
  Future<UpdatePlan> plan() async =>
      byHand == null ? (package: packageNames.last, byHand: null) : (package: null, byHand: byHand);

  @override
  Future<File> placeFor(String package) async => MemoryFile();

  @override
  Future<void> prepare(File package, Version version) {
    asked.add('prepare $version');
    return preparing.future;
  }

  @override
  Future<bool> install() {
    asked.add('install');
    return installing.future;
  }
}

/// Files take real time, which stands still in a widget test.
class MemoryFile extends Fake implements File {
  final _content = BytesBuilder();
  bool _exists = false;

  @override
  bool existsSync() => _exists;

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async {
    _exists = true;
    return _OpenMemoryFile(_content);
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    _exists = false;
    return this;
  }
}

class _OpenMemoryFile extends Fake implements RandomAccessFile {
  _OpenMemoryFile(this._content);

  final BytesBuilder _content;

  @override
  Future<RandomAccessFile> writeFrom(List<int> buffer, [int start = 0, int? end]) async {
    _content.add(buffer);
    return this;
  }

  @override
  Future<void> close() async {}
}

/// A package that arrives when a test says so, and the pages that were opened.
class FakeSite {
  // The test closes it.
  // ignore: close_sinks
  late StreamController<List<int>> arriving;
  final opened = <Uri>[];
  bool hasBrowser = true;

  List<Override> get overrides => [
    fetchPackageProvider.overrideWithValue((address) {
      arriving = StreamController();
      return arriving.stream;
    }),
    openPageProvider.overrideWithValue((page) async {
      opened.add(page);
      return hasBrowser;
    }),
  ];
}
