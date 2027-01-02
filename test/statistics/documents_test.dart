import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/statistics/trail.dart';

/// The app itself does not tell anybody what it counts. So STATISTICS.md and the privacy policy have to say
/// everything that the code can send, and nobody would notice if they did not.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final document = File('STATISTICS.md').readAsStringSync();
  final policy = File('site/privacy.html').readAsStringSync();

  /// Every event, with what can be said about it.
  final events = {
    for (final kind in EventKind.values)
      kind.key: {for (final property in kind.properties) property.key},
  };

  /// What stands in the document below [heading].
  String part(String heading) {
    final parts = document.split('\n## ').where((part) => part.startsWith('$heading\n'));
    expect(parts, hasLength(1), reason: heading);
    return parts.single;
  }

  /// The cells of every row in the tables of [text]. The first one is always a name.
  List<List<String>> rows(String text) => [
    for (final line in text.split('\n'))
      if (line.startsWith('| `')) line.split('|').skip(1).toList(),
  ];

  Set<String> names(String cell) => {
    for (final match in RegExp('`([^`]*)`').allMatches(cell)) match[1]!,
  };

  final postHog = PostHog(
    statisticsTarget(key: 'phc_test', host: 'https://statistics.test', isTest: true)!,
    version: '1.0.0',
    send: (_, _, {headers = const {}}) => throw StateError('Nothing is sent here.'),
  );

  /// What is sent with every event, whatever it is.
  Set<String> withEveryEvent() {
    // It says nothing of its own.
    final event = Event.feedbackOpen();
    expect(event.kind.properties, isEmpty);
    final message = postHog.write(event, id: '1');
    final options = message.remove('options')! as Map<String, Object?>;
    final properties = message.remove('properties')! as Map<String, Object?>;
    return {...message.keys, ...options.keys, ...properties.keys}..remove('event');
  }

  /// What only an error says, with everything that there can be.
  Set<String> withAnError() {
    final message = postHog.writeReport(
      ErrorReport(type: 'StateError'),
      id: '1',
      trail: Trail(version: '1.0.0', page: '/board'),
      device: (processor: 'x64', systemVersion: '10.0'),
    );
    return {...(message['properties']! as Map<String, Object?>).keys}..removeAll(withEveryEvent());
  }

  group('STATISTICS.md', () {
    const answers = 'The questions, and the events that answer them';

    test('has every event, with all that it says', () {
      final told = rows(part(answers));
      expect({for (final [name, _, says, ...] in told) names(name).single: names(says)}, events);
      expect(told, hasLength(events.length));
    });

    test('says which question each event answers', () {
      final [introduction, ...questions] = part(answers).split('\n### ');
      expect(rows(introduction), isEmpty);
      for (final question in questions) {
        expect(question.split('\n| ').first, contains('?'));
      }
    });

    test('has every value', () {
      expect(
        {
          for (final [name, values, ...] in rows(part('What the events say')))
            names(name).single: names(values),
        },
        {
          for (final property in Property.values)
            property.key: {for (final value in property.allowed) '$value'},
        },
      );
    });

    test('says what every event has', () {
      expect({
        for (final [name, ...] in rows(part('What every event has'))) names(name).single,
      }, withEveryEvent());
    });

    test('says what an error has', () {
      final text = part('Errors and crashes');
      expect({for (final [name, ...] in rows(text)) names(name).single}, withAnError());
      expect(text, contains('up to ${ErrorReport.maxFrames} places'));
      expect(text, contains('The last ${Trail.maxSteps} things'));
      expect(text, contains('no more than ${Statistics.maxReports} of them'));
    });
  });

  group('the privacy policy', () {
    /// The names in the attribute [name], and the words that stand for them.
    List<({List<String> names, String words})> told(String name) => [
      for (final match in RegExp('$name="([^"]*)">([^<]*)<').allMatches(policy))
        (names: match[1]!.split(' '), words: match[2]!),
    ];

    test('tells of every event, and of all that it says', () {
      final sent = told('data-event');
      expect({
        for (final (names: [event, ...says], words: _) in sent) event: {...says},
      }, events);
      expect(sent, hasLength(events.length));
      for (final (:names, :words) in sent) {
        expect(words.length, greaterThan(15), reason: names.first);
      }
    });

    test('says what every event has', () {
      final (:names, :words) = told('data-with-every-event').single;
      // Nobody gets an app that has this one.
      expect({...names, 'is_test'}, withEveryEvent());
      expect(words, contains('the random number'));
    });

    test('tells of errors, and of all that is in them', () {
      final (:names, :words) = told('data-error-report').single;
      expect({...names}, withAnError());
      expect(words, contains('where in our code'));
    });

    test('calls the buttons what the app does', () {
      final texts = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map;
      final buttons = {for (final match in RegExp('“([^”]*)”').allMatches(policy)) match[1]!};
      expect(buttons, hasLength(greaterThan(3)));
      expect(texts.values, containsAll(buttons));
    });
  });

  test('every build of a release gets the key, and nothing else does', () {
    final workflow = File('.github/workflows/ci.yml').readAsStringSync();
    final builds = [
      for (final match in RegExp(r'flutter build (?:.*\\\n)*.*').allMatches(workflow)) match[0]!,
    ];
    expect(builds, isNotEmpty);
    expect(builds, everyElement(contains(r'$STATISTICS')));
    expect(workflow, contains("github.ref_type == 'tag' && vars.POSTHOG_KEY &&"));
  });
}
