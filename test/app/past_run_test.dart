import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/app/android_trace.dart';
import 'package:rooklab/app/past_run.dart';
import 'package:rooklab/statistics/error_report.dart';

import '../support/files.dart';

/// Protocol Buffers, as far as the test needs them.
List<int> _number(int value) =>
    value < 0x80 ? [value] : [value & 0x7f | 0x80, ..._number(value >> 7)];

List<int> _numberField(int field, int value) => [..._number(field << 3), ..._number(value)];
List<int> _part(int field, List<int> bytes) => [
  ..._number(field << 3 | 2),
  ..._number(bytes.length),
  ...bytes,
];
List<int> _text(int field, String text) => _part(field, utf8.encode(text));

const _library = '/data/app/~~aB3==/app.rooklab-x9==/base.apk!libstockfish.so';

/// What Android writes about a crash in Stockfish, in a thread of its own.
final _tombstone = Uint8List.fromList([
  ..._numberField(1, 1),
  ..._text(2, 'google/phone/phone:14/…'),
  ..._numberField(6, 4711),
  ..._part(10, [
    ..._numberField(1, 11),
    ..._text(2, 'SIGSEGV'),
    ..._numberField(3, 1),
    ..._text(4, 'SEGV_MAPERR'),
  ]),
  ..._text(14, 'Ada was here'),
  for (final (id, function) in [(4700, 'another thread'), (4711, 'search')])
    ..._part(16, [
      ..._numberField(1, id),
      ..._part(2, [
        ..._text(2, 'name of the thread'),
        ..._part(4, [
          ..._numberField(1, 0x1f00),
          ..._text(4, '$function(int) (.__uniq.190462215528616872930035678816392364378)'),
          ..._text(6, _library),
        ]),
        ..._part(4, [
          ..._numberField(1, 0x123456),
          ..._text(6, '/apex/com.android.runtime/lib64/bionic/libc.so'),
        ]),
      ]),
    ]),
  // Numbers with a fixed length, which are skipped.
  ..._number(18 << 3 | 1),
  ...List.filled(8, 0xff),
  ..._number(19 << 3 | 5),
  ...List.filled(4, 0xff),
]);

const _noAnswer = '''
----- pid 4711 at 2027-01-02 10:00:00.000000000+1300 -----
Cmd line: app.rooklab

"Signal Catcher" daemon prio=10 tid=6 Runnable
  native: #00 pc 0000000000000001  /system/lib64/libart.so (other+1)

"main" prio=5 tid=1 Native
  | group="main" sCount=1 ucsCount=0 flags=1 obj=0x72a1e1e8 self=0xb400007b
  native: #00 pc 000000000009ddcc  /apex/com.android.runtime/lib64/bionic/libc.so (__epoll_pwait+12) (BuildId: 01331f74)
  native: #01 pc 0000000000a1b2c3  /data/app/~~aB3==/app.rooklab-x9==/base.apk!libflutter.so (offset 0x1000) (BuildId: ff)
  native: #02 pc 0000000000000abc  /data/app/~~aB3==/app.rooklab-x9==/base.apk!libapp.so (???)
  at android.os.MessageQueue.nativePollOnce(Native method)
  at android.os.Looper.loop(Looper.java:313)
  at app.rooklab.MainActivity.onCreate(MainActivity.kt:25)

"another" prio=5 tid=2 Native
  at java.lang.Object.wait(Object.java:1)
''';

void main() {
  final time = DateTime(2027, 1, 2, 10);

  List<String> places(ErrorReport report) => [for (final frame in report.frames) '$frame'];

  group('on Android', () {
    ErrorReport read(Map<String, Object?> crash) => readAndroidCrash({
      'time': time.millisecondsSinceEpoch,
      'status': 11,
      'trace': null,
      ...crash,
    })!;

    test('a crash in a library says where it was', () {
      final report = read({'kind': 'native', 'trace': _tombstone});
      expect(report.type, 'SIGSEGV');
      expect(report.reason, 'a crash in a library: SEGV_MAPERR');
      expect(places(report), ['search(int) (libstockfish.so)', 'libc.so+0x123456 (libc.so)']);
      expect(report.frames.map((frame) => frame.isOurs), [true, false]);
      expect((report.isCrash, report.isHandled, report.time), (true, false, time));
      expect(jsonEncode(report.toJson()), isNot(contains('Ada')));
    });

    test('it need not say anything', () {
      for (final trace in [null, Uint8List(0), _tombstone.sublist(0, 80), utf8.encode('text')]) {
        final report = read({'kind': 'native', 'trace': trace});
        expect(report.type, 'Signal 11');
        expect(report.frames, isEmpty);
      }
    });

    test('when it did not answer, it says what it was doing', () {
      final report = read({'kind': 'no_answer', 'trace': utf8.encode(_noAnswer)});
      expect(report.type, 'NoAnswer');
      expect(places(report), [
        '__epoll_pwait (libc.so)',
        'libflutter.so+0xa1b2c3 (libflutter.so)',
        'libapp.so+0xabc (libapp.so)',
        'android.os.MessageQueue.nativePollOnce (Native method)',
        'android.os.Looper.loop (Looper.java:313)',
        'app.rooklab.MainActivity.onCreate (MainActivity.kt:25)',
      ]);
      expect(report.frames.map((frame) => frame.isOurs), [false, true, true, false, false, true]);
      expect(readMainThread('no threads'), isEmpty);
    });

    test('a crash in Kotlin says what its note says', () {
      final report = read({
        'kind': 'kotlin',
        'type': 'java.lang.IllegalStateException',
        'frames': [
          ['app.rooklab.MainActivity.save', 'MainActivity.kt', 99],
          ['android.os.Looper.loop', null, -1],
        ],
      });
      expect(report.type, 'java.lang.IllegalStateException');
      expect(places(report), [
        'app.rooklab.MainActivity.save (MainActivity.kt:99)',
        'android.os.Looper.loop (?)',
      ]);
    });

    test('the other reasons have a name', () {
      expect(
        [
          for (final kind in ['no_memory', 'start', 'greedy', 'unknown']) read({'kind': kind}).type,
        ],
        ['NoMemory', 'NoStart', 'TooGreedy', 'Crash'],
      );
      expect(readAndroidCrash({'time': 0, 'kind': 'from a newer version'}), isNull);
    });
  });

  group('on Windows', () {
    late Directory folder;
    late File note;
    final since = DateTime.now().subtract(const Duration(hours: 1));

    setUp(() {
      folder = Directory.systemTemp.createTempSync('rooklab-crash');
      addTearDown(() => folder.deleteSync(recursive: true));
      note = File('${folder.path}/$windowsCrashName');
    });

    test('there is a note about a crash, which is read once', () async {
      expect(await readWindowsCrash(folder, since), isNull);
      note.writeAsStringSync('c000001d\nflutter_windows.dll 1a2b3c\nntdll.dll 5d\n');
      final report = (await readWindowsCrash(folder, since))!;
      expect(report.type, 'EXCEPTION_ILLEGAL_INSTRUCTION');
      expect(places(report), [
        'flutter_windows.dll+0x1a2b3c (flutter_windows.dll)',
        'ntdll.dll+0x5d (ntdll.dll)',
      ]);
      expect(report.frames.map((frame) => frame.isOurs), [true, false]);
      expect(note.existsSync(), isFalse);
    });

    test('whatever else is in the file is not taken', () async {
      note.writeAsStringSync('Dear Ada, this is no crash.');
      expect(await readWindowsCrash(folder, since), isNull);
      note.writeAsStringSync('c0009999\nC:\\Users\\Ada\\x.dll 1a\nAda Lovelace\nrooklab.exe zz\n');
      final report = (await readWindowsCrash(folder, since))!;
      expect(report.type, 'Exception 0xc0009999');
      expect(report.frames, isEmpty);
    });

    test('an old one is over', () async {
      note.writeAsStringSync('c0000005\n');
      expect(await readWindowsCrash(folder, DateTime.now().add(const Duration(hours: 1))), isNull);
      expect(note.existsSync(), isFalse);
    });
  });

  test('knows the version of a system', () {
    expect(
      {
        for (final words in [
          '"Windows 11 Pro" 10.0 (Build 26300)',
          'Version 15.1 (Build 24B83)',
          'Linux 6.8.0-45-generic #45~22.04.1-Ubuntu SMP PREEMPT_DYNAMIC Wed Sep 11',
          'something else',
        ])
          systemVersionIn(words),
      },
      {'10.0.26300', '15.1', '6.8.0', null},
    );
  });

  group('when the app starts', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(crashesChannel, null);
    });

    test('Android says what it knows', () async {
      messenger.setMockMethodCallHandler(crashesChannel, (call) async {
        expect(call.method, 'read');
        expect(call.arguments, {'since': time.millisecondsSinceEpoch});
        return {
          'system': '14',
          'crashes': [
            {'kind': 'no_memory', 'time': time.millisecondsSinceEpoch, 'status': 0, 'trace': null},
          ],
        };
      });
      final (:device, :crashes) = await readPastRun(time);
      expect(device.systemVersion, '14');
      expect(device.processor, isNotEmpty);
      expect(crashes.single.type, 'NoMemory');
    });

    test('it goes on if Android does not answer', () async {
      final reported = collectReportedErrors();
      final (:device, :crashes) = await readPastRun(time);
      expect(device.systemVersion, isNull);
      expect(crashes, isEmpty);
      expect(reported.single, isA<MissingPluginException>());
    });

    test('the other systems say which version they are', () async {
      for (final system in [TargetPlatform.windows, TargetPlatform.linux]) {
        debugDefaultTargetPlatformOverride = system;
        final (:device, :crashes) = await readPastRun(DateTime.now());
        expect(device.systemVersion, matches(r'^\d+(\.\d+)*$'));
        expect(crashes, isEmpty);
      }
    });
  });
}
