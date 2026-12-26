import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The web page has nobody who notices when something it refers to is renamed.
void main() {
  final pages = {
    for (final file in Directory('site').listSync().whereType<File>())
      if (file.path.endsWith('.html')) file.uri.pathSegments.last: file.readAsStringSync(),
  };
  final all = pages.values.join();

  Iterable<String> attributes(String name) =>
      RegExp('\\b$name="([^"]*)"').allMatches(all).map((match) => match[1]!);

  test('every file that the page needs is there', () {
    final needed = [
      ...attributes('src'),
      ...attributes('href'),
      for (final set in attributes('srcset'))
        ...set.split(',').map((e) => e.trim().split(' ').first),
      ...RegExp(r'url\("([^"]*)"\)')
          .allMatches(File('site/style.css').readAsStringSync())
          .map((match) => match[1]!),
    ].where((address) => address.startsWith('/') && address != '/').toSet();
    expect(needed, hasLength(greaterThan(10)));
    for (final address in needed) {
      expect(File('site$address').existsSync(), isTrue, reason: address);
    }
  });

  test('every place on the page that it links to is there', () {
    for (final link in attributes('href').where((address) => address.startsWith('#'))) {
      expect(attributes('id'), contains(link.substring(1)));
    }
  });

  test('every download is part of a release', () {
    final downloads = RegExp('releases/latest/download/([^"]+)"')
        .allMatches(all)
        .map((match) => match[1]!);
    final workflow = File('.github/workflows/ci.yml').readAsStringSync();
    expect(downloads, hasLength(6));
    for (final name in downloads) {
      expect(workflow, contains('packages/$name'));
    }
  });

  test('every document that the page links to is in the repository', () {
    final documents = RegExp('RookLab/blob/main/([^"#]+)')
        .allMatches(all)
        .map((match) => match[1]!);
    expect(documents, isNotEmpty);
    for (final path in documents) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('the page asks nothing of other sites, and runs no scripts', () {
    expect(all, isNot(contains('<script')));
    expect(attributes('src'), everyElement(startsWith('/')));
  });
}
