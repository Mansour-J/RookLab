import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/updates/app_release.dart';

import '../support/updates.dart';

void main() {
  test('versions are compared as numbers', () {
    final sorted = [
      '1.10.0',
      '1.9.0',
      '2.0.0',
      '1.9.10',
      '1.9.9',
      '0.99.99',
    ].map(Version.parse).toList()..sort();
    expect(sorted.map((it) => '$it'), ['0.99.99', '1.9.0', '1.9.9', '1.9.10', '1.10.0', '2.0.0']);
    expect(Version.parse('1.2.0'), const Version(1, 2, 0));
    expect({Version.parse('1.2.0'), const Version(1, 2, 0)}, hasLength(1));
  });

  for (final text in [
    '',
    '1.2',
    '1.2.3.4',
    'v1.2.3',
    '1.2.3-beta',
    '1.2.x',
    ' 1.2.3',
    '9999999.0.0',
  ]) {
    test('"$text" is no version', () => expect(() => Version.parse(text), throwsFormatException));
  }

  group('a release', () {
    AppRelease? read(Map<String, Object?> json) => readRelease(jsonEncode(json));

    test('has a version, notes, a page and packages', () {
      final release = read(releaseJson('1.10.0'))!;
      expect(release.version, const Version(1, 10, 0));
      expect(release.page, Uri.parse('https://github.com/Mansour-J/RookLab/releases/tag/v1.10.0'));
      expect(release.packages.keys, {...packageNames, checksumsName});
      final package = release.packages['RookLab-windows-x64.zip']!;
      expect('${package.address}', addressOf('1.10.0', 'RookLab-windows-x64.zip'));
      expect(package.bytes, 3);
      expect(package.sha256, hasLength(64));
      expect(release.packages[checksumsName]!.sha256, isNull);
    });

    test('is ignored as long as it is a draft or a trial', () {
      expect(read({...releaseJson('2.0.0'), 'draft': true}), isNull);
      expect(read({...releaseJson('2.0.0'), 'prerelease': true}), isNull);
    });

    test('can have no notes', () {
      expect(read({...releaseJson('2.0.0'), 'body': null})!.notes, isEmpty);
    });

    test('leaves out what is still being uploaded', () {
      final json = releaseJson('2.0.0');
      ((json['assets']! as List).first as Map)['state'] = 'starter';
      expect(read(json)!.packages, hasLength(packageNames.length));
    });

    for (final address in [
      'http://github.com/Mansour-J/RookLab/releases/download/v2.0.0/RookLab-android-arm32.apk',
      'https://example.com/Mansour-J/RookLab/releases/download/v2.0.0/RookLab-android-arm32.apk',
      'https://github.com.example.com/Mansour-J/RookLab/releases/download/v2.0.0/RookLab-android-arm32.apk',
      'https://github.com@example.com/Mansour-J/RookLab/releases/download/v2.0.0/RookLab-android-arm32.apk',
      'https://github.com/Somebody/RookLab/releases/download/v2.0.0/RookLab-android-arm32.apk',
      'https://github.com/Mansour-J/RookLab/releases/download/v1.0.0/RookLab-android-arm32.apk',
      'https://github.com/Mansour-J/RookLab/releases/download/v2.0.0/../../../../x',
    ]) {
      test('is refused with a file at $address', () {
        final json = releaseJson('2.0.0');
        ((json['assets']! as List).first as Map)['browser_download_url'] = address;
        expect(() => read(json), throwsFormatException);
      });
    }

    for (final (name, text) in [
      ('no JSON', '<html>'),
      ('nothing', ''),
      ('a list', '[]'),
      ('something else', '{"message": "Not Found"}'),
      ('another kind of version', jsonEncode({...releaseJson('2.0.0'), 'tag_name': 'nightly'})),
      (
        'a trial version by its name',
        jsonEncode({...releaseJson('2.0.0'), 'tag_name': 'v2.0.0-rc1'}),
      ),
      ('an odd size', jsonEncode(releaseJson('2.0.0', bytes: -1))),
      (
        'an odd file',
        jsonEncode({
          ...releaseJson('2.0.0'),
          'assets': [null],
        }),
      ),
    ]) {
      test('is not read from $name', () => expect(() => readRelease(text), throwsFormatException));
    }
  });

  group('checksums', () {
    final a = 'A1' * 32;
    final b = 'b2' * 32;

    test('are read as sha256sum writes them', () {
      expect(readChecksums('$a  one.zip\r\n$b *two.apk\n\n'), {
        'one.zip': a.toLowerCase(),
        'two.apk': b,
      });
    });

    for (final text in ['Not Found', '$a one.zip', '${a}00  one.zip', '$a  a b', '$a  x\n$b  x']) {
      test('are not read from "$text"', () {
        expect(() => readChecksums(text), throwsFormatException);
      });
    }
  });

  group('notes', () {
    test('lose the signs of Markdown', () {
      expect(plainText(releaseNotes), '''
Added
• Updates in the app itself. Go to Settings and see the documentation
• A new board
If you update from an older version, nothing changes.''');
    });

    test('keep signs that mean something', () {
      expect(plainText('2 * 3 * 4, snake_case, 1. e4 <b>'), '2 * 3 * 4, snake_case, 1. e4 <b>');
    });

    test('hide nothing', () {
      expect(plainText('ab\u202ecd\u0007e\u200bf'), 'abcdef');
    });

    test('have an end', () {
      expect(plainText('word ' * 5000).length, lessThan(5010));
    });
  });

  test('the packages are those that are made for a release', () {
    final workflow = File('.github/workflows/ci.yml').readAsStringSync();
    for (final name in packageNames) {
      expect(workflow, contains('packages/$name'));
    }
    expect(workflow, contains('tee $checksumsName'));
  });
}
