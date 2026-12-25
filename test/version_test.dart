import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/features/settings/app_version.dart';

void main() {
  test('the version is the same everywhere', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(RegExp(r'^version: (.+)\+\d+$', multiLine: true).firstMatch(pubspec)?[1], appVersion);
    expect(File('CHANGELOG.md').readAsStringSync(), contains('## [$appVersion]'));
  });
}
