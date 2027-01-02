import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/app/android_trace.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/post_hog.dart';

/// What the app runs on, and how it has crashed since some time.
typedef PastRun = ({DeviceFacts device, List<ErrorReport> crashes});

/// Asks for it. It must not fail. Tests replace it.
final pastRunProvider = Provider<Future<PastRun> Function(DateTime since)>((ref) => readPastRun);

/// The other side is in Crashes.kt.
const crashesChannel = MethodChannel('app.rooklab/crashes');

/// Nobody can catch a crash, so the app finds out about it when it is started the next time. Android remembers why an app
/// has ended, and our program for Windows writes it down itself. On the other systems nothing is known.
Future<PastRun> readPastRun(DateTime since) async {
  final isAndroid = defaultTargetPlatform == TargetPlatform.android;
  // To Dart, Android only says the name of its build.
  var version = isAndroid ? null : systemVersionIn(Platform.operatingSystemVersion);
  var crashes = const <ErrorReport>[];
  try {
    if (isAndroid) {
      final answer = await crashesChannel.invokeMapMethod<String, Object?>('read', {
        'since': since.millisecondsSinceEpoch,
      });
      version = answer?['system'] as String?;
      crashes = [
        for (final crash in (answer?['crashes'] as List<Object?>?) ?? const [])
          ?readAndroidCrash((crash! as Map).cast()),
      ];
    } else if (defaultTargetPlatform == TargetPlatform.windows) {
      crashes = [?await readWindowsCrash(Directory.systemTemp, since)];
    }
  } on Object catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'RookLab',
        context: ErrorDescription('while looking for crashes'),
      ),
    );
  }
  return (
    device: (processor: Abi.current().toString().split('_').last, systemVersion: version),
    crashes: crashes,
  );
}

/// The number in what a system says about its version, or null if there is none:
/// `"Windows 11 Pro" 10.0 (Build 26300)`, `Version 15.1 (Build 24B83)`, `Linux 6.8.0-45-generic #45~22.04.1-Ubuntu …`.
String? systemVersionIn(String words) {
  final build = RegExp(r'^"?Windows.* (\d+\.\d+) \(Build (\d+)\)').firstMatch(words);
  if (build != null) return '${build[1]}.${build[2]}';
  return RegExp(r'\d+(\.\d+)*').firstMatch(words)?[0];
}

/// Reads what Android says about one [crash]. Null if it is of a kind that this does not know.
ErrorReport? readAndroidCrash(Map<String, Object?> crash) {
  final trace = crash['trace'] as Uint8List?;
  final time = DateTime.fromMillisecondsSinceEpoch(crash['time']! as int);
  ErrorReport of(String type, String reason, [List<Frame> frames = const []]) => ErrorReport(
    type: type,
    reason: reason,
    frames: frames,
    isHandled: false,
    isCrash: true,
    time: time,
  );
  switch (crash['kind']) {
    case 'kotlin':
      return of('${crash['type']}', 'a crash in Kotlin or Java', [
        for (final frame in crash['frames']! as List<Object?>)
          if (frame case [final String function, final String? file, final int line])
            javaFrame(function, file: file, line: line < 0 ? null : line),
      ]);
    case 'native':
      final tombstone = trace == null ? null : readTombstone(trace);
      return of(
        tombstone?.signal ?? 'Signal ${crash['status']}',
        ['a crash in a library', ?tombstone?.code].join(': '),
        tombstone?.frames ?? const [],
      );
    case 'no_answer':
      return of(
        'NoAnswer',
        'the app did not answer for several seconds',
        trace == null ? const [] : readMainThread(String.fromCharCodes(trace)),
      );
    case 'no_memory':
      return of('NoMemory', 'Android has ended the app, because there was too little memory');
    case 'start':
      return of('NoStart', 'Android could not start the app');
    case 'greedy':
      return of('TooGreedy', 'Android has ended the app, because it used too much');
    case 'unknown':
      return of('Crash', 'nothing more is known about it');
    default:
      return null;
  }
}

/// The name of the file that `windows/runner/crash_note.cpp` writes.
const windowsCrashName = 'rooklab-crash.txt';

/// Reads what our program has written in this [folder] when it crashed, and deletes it. Null if it has not, or not
/// after [since].
Future<ErrorReport?> readWindowsCrash(Directory folder, DateTime since) async {
  final file = File('${folder.path}${Platform.pathSeparator}$windowsCrashName');
  if (!file.existsSync()) return null;
  final time = file.lastModifiedSync();
  final text = String.fromCharCodes(await file.readAsBytes());
  await file.delete();
  // Any program can write there, so nothing is taken that does not look as it should.
  final [first, ...places] = text.trim().split(RegExp(r'\r?\n'));
  if (time.isBefore(since) || !RegExp(r'^[0-9a-f]{8}$').hasMatch(first)) return null;
  return ErrorReport(
    type: _windowsNames[first] ?? 'Exception 0x$first',
    reason: 'a crash in a library or program',
    frames: [
      for (final place in places)
        if (RegExp(r'^([\w.+-]{1,60}) ([0-9a-f]+)$').firstMatch(place) case final match?)
          Frame(
            language: 'native',
            function: '${match[1]}+0x${match[2]}',
            file: match[1],
            isOurs: !_ofWindows.contains(match[1]!.toLowerCase()),
          ),
    ],
    isHandled: false,
    isCrash: true,
    time: time,
  );
}

/// The libraries in which most crashes end, whoever was wrong.
const _ofWindows = {
  'ntdll.dll',
  'kernel32.dll',
  'kernelbase.dll',
  'ucrtbase.dll',
  'user32.dll',
  'vcruntime140.dll',
  'msvcp140.dll',
  'combase.dll',
};

/// What https://learn.microsoft.com/windows/win32/debug/getexceptioncode calls them.
const _windowsNames = {
  'c0000005': 'EXCEPTION_ACCESS_VIOLATION',
  'c000001d': 'EXCEPTION_ILLEGAL_INSTRUCTION',
  'c00000fd': 'EXCEPTION_STACK_OVERFLOW',
  'c0000094': 'EXCEPTION_INT_DIVIDE_BY_ZERO',
  'c0000374': 'STATUS_HEAP_CORRUPTION',
  'e06d7363': 'C++ exception',
  '80000003': 'EXCEPTION_BREAKPOINT',
};
