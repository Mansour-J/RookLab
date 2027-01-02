import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/log_line.dart';
import 'package:rooklab/statistics/trail.dart';

/// As Dart writes it in a release, with what it can also have in a build for trying out.
const _trace = '''
#0      _PlayState._answer.<anonymous closure> (package:rooklab/features/play/play_controller.dart:641)
#1      new Queue.of (dart:collection/queue.dart:12:7)
<asynchronous suspension>
#2      _RenderObject.layout (package:flutter/src/rendering/object.dart:2715:7)
#3      main (file:///C:/Users/Ada%20Lovelace/RookLab/lib/main.dart:7:3)
#4      _startIsolate (dart:isolate-patch/isolate_patch.dart)
What Ada wrote herself
''';

void main() {
  Map<String, Object?> exceptionOf(ErrorReport report) {
    // As it arrives there.
    final json = jsonDecode(jsonEncode(report.toJson())) as Map<String, Object?>;
    return ((json[r'$exception_list']! as List).single as Map).cast();
  }

  test('reads where an error was, without the folders of anybody', () {
    final frames = Frame.readAll(StackTrace.fromString(_trace));
    expect(frames.map((frame) => '$frame'), [
      '_PlayState._answer.<anonymous closure> (lib/features/play/play_controller.dart:641)',
      'new Queue.of (dart:collection/queue.dart:12)',
      '_RenderObject.layout (package:flutter/src/rendering/object.dart:2715)',
      'main (main.dart:7)',
      '_startIsolate (dart:isolate-patch/isolate_patch.dart)',
    ]);
    expect(frames.map((frame) => frame.isOurs), [true, false, false, false, false]);
  });

  test('reads what Dart says here and now', () {
    final frames = Frame.readAll(StackTrace.current);
    expect(frames.first.file, 'error_report_test.dart');
    expect(frames.first.line, greaterThan(30));
  });

  test('has the form that PostHog wants, with the place where it happened at the end', () {
    final exception = exceptionOf(
      ErrorReport(
        type: 'StateError',
        reason: 'No element',
        frames: Frame.readAll(StackTrace.fromString(_trace)),
        isHandled: false,
      ),
    );
    expect(exception, {
      'type': 'StateError',
      'value': 'No element',
      'mechanism': {'type': 'generic', 'handled': false, 'synthetic': false},
      'stacktrace': {'type': 'raw', 'frames': hasLength(5)},
    });
    expect(((exception['stacktrace']! as Map)['frames'] as List).last, {
      'platform': 'custom',
      'lang': 'dart',
      'function': '_PlayState._answer.<anonymous closure>',
      'filename': 'lib/features/play/play_controller.dart',
      'lineno': 641,
      'in_app': true,
      'resolved': true,
    });
  });

  test('leaves out the places if there are none', () {
    final report = ErrorReport(type: 'NoMemory', isCrash: true);
    expect(exceptionOf(report), isNot(contains('stacktrace')));
    expect(report.toJson()[r'$exception_level'], 'fatal');
    expect(ErrorReport(type: 'StateError').toJson()[r'$exception_level'], 'error');
  });

  test('keeps the place where an endless error began', () {
    final report = ErrorReport(
      type: 'StackOverflowError',
      frames: [for (var i = 0; i < 9000; i++) Frame(language: 'dart', function: 'call$i')],
    );
    expect(report.frames, hasLength(ErrorReport.maxFrames));
    expect(report.frames.first.function, 'call0');
  });

  test('knows the same error again by where it was', () {
    ErrorReport at(int line, {String reason = ''}) => ErrorReport(
      type: 'RangeError',
      reason: reason,
      frames: [Frame(language: 'dart', function: 'show', file: 'lib/a.dart', line: line)],
    );
    expect(at(1, reason: '5 is not in 0..3').key, at(1, reason: '7 is not in 0..3').key);
    expect(at(1).key, isNot(at(2).key));
    final crash = ErrorReport(type: 'NoMemory', reason: 'one');
    expect(crash.key, isNot(ErrorReport(type: 'NoMemory', reason: 'another').key));
  });

  group('the last steps', () {
    test('are still there after a restart, but no more than a few', () {
      final trail = Trail(version: '1.0.0')..open('/books/:id');
      for (var i = 0; i < 150; i++) {
        trail.addLine(LogLine.analysisStart(i));
      }
      final again = Trail.read(jsonDecode(jsonEncode(trail)))!;
      expect(again.version, '1.0.0');
      expect(again.session, trail.session);
      expect(again.page, '/books/:id');
      final steps = again.stepsUntil(DateTime.now());
      expect(steps, hasLength(Trail.maxStepsOfError));
      expect(steps.last[r'$message'], 'the analysis of games begins {games: 149}');
      expect(DateTime.parse('${steps.last[r'$timestamp']}').isUtc, isTrue);
      expect(again.takeUnsent(), hasLength(Trail.maxSteps));
      expect(again.takeUnsent(), isEmpty);
      expect(Trail.read(jsonDecode(jsonEncode(again)))!.takeUnsent(), isEmpty);
    });

    test('are those before the error', () {
      final now = DateTime(2027);
      Step at(DateTime time, String page) =>
          (time: time, level: LogLevel.info, words: page, facts: const {});
      final trail = Trail(
        version: '1.0.0',
        steps: [at(now, '/play'), at(now.add(const Duration(minutes: 1)), '/board')],
      );
      expect(trail.stepsUntil(now).single[r'$message'], '/play');
    });

    test('can be anything in a file, and then there are none', () {
      for (final odd in <Object?>[
        null,
        'text',
        {'version': 1, 'steps': <Object>[]},
      ]) {
        expect(Trail.read(odd), isNull);
      }
      final some = Trail.read({
        'version': '1.0.0',
        'session': 'this one',
        'page': 3,
        'steps': [
          [1, 2, 3],
          [0, 9, 'no such level', <String, Object>{}],
          [
            0,
            0,
            'right',
            <String, Object?>{'nothing': null},
          ],
        ],
        'unsent': 1,
      })!;
      expect(some.page, isNull);
      expect(some.stepsUntil(DateTime.now()), hasLength(1));
    });
  });
}
