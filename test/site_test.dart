import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/features/settings/feedback_draft.dart';

/// The website has nobody who notices when something it refers to is renamed.
void main() {
  final pages = {
    for (final file in Directory('site').listSync().whereType<File>())
      if (file.path.endsWith('.html')) file.uri.pathSegments.last: file.readAsStringSync(),
  };
  final all = pages.values.join();

  Iterable<String> attributes(String name, [String? page]) =>
      RegExp('\\b$name="([^"]*)"').allMatches(page ?? all).map((match) => match[1]!);

  /// Everything that a browser loads by itself to show the pages.
  final loaded = {
    ...attributes('src'),
    ...attributes('poster'),
    for (final set in attributes('srcset')) ...set.split(',').map((e) => e.trim().split(' ').first),
  };

  /// The films are not in the repository. Netlify gets the ones that are in this list.
  final films = [
    for (final line in File('tool/film/films.sha256').readAsLinesSync()) line.split('  ').last,
  ];

  test('every file that the pages need is there', () {
    final needed = {
      ...loaded,
      ...attributes('href').map((address) => address.split('#').first),
      ...RegExp(r'url\("([^"]*)"\)')
          .allMatches(File('site/style.css').readAsStringSync())
          .map((match) => match[1]!),
    }.where((address) => address.startsWith('/') && address != '/');
    expect(needed, hasLength(greaterThan(10)));
    for (final address in needed.where((address) => !address.endsWith('.mp4'))) {
      expect(File('site$address').existsSync(), isTrue, reason: address);
    }
    expect(needed.where((address) => address.endsWith('.mp4')), {
      for (final film in films) '/film/$film',
    });
    expect(films, hasLength(6));
  });

  test('a film begins at a click on its picture', () {
    // Chrome does that only once it knows how long the film is.
    expect(attributes('preload'), List.filled(films.length, 'metadata'));
  });

  test('every picture is on a page', () {
    // The card that other sites show when somebody links to this one, and the picture of the readme.
    final elsewhere = {
      ...attributes('content').map((address) => address.split('mansour.co.nz').last),
      ...RegExp(r'\(site(/[^)]+)\)')
          .allMatches(File('README.md').readAsStringSync())
          .map((match) => match[1]!),
    };
    for (final file in Directory('site/img').listSync().whereType<File>()) {
      final address = '/img/${file.uri.pathSegments.last}';
      expect({...loaded, ...attributes('href'), ...elsewhere}, contains(address));
    }
  });

  test('every place on a page that something links to is there', () {
    for (final MapEntry(key: name, value: page) in pages.entries) {
      for (final link in attributes('href', page).where((address) => address.contains('#'))) {
        if (link.startsWith('http')) continue;
        final [path, place] = link.split('#');
        final target = path.isEmpty ? page : pages[path == '/' ? 'index.html' : path.substring(1)];
        expect(attributes('id', target), contains(place), reason: '$name links to $link');
      }
    }
    // The app and the readme of older versions lead there.
    expect(attributes('id', pages['index.html']), contains('download'));
  });

  test('every page has the same top and bottom, and says which one it is', () {
    for (final MapEntry(key: name, value: page) in pages.entries) {
      String part(String page, String tag) => RegExp(
        '<$tag.*</$tag>',
        dotAll: true,
      ).firstMatch(page)![0]!.replaceAll(' aria-current="page"', '');
      expect(part(page, 'header'), part(pages['index.html']!, 'header'), reason: name);
      expect(part(page, 'footer'), part(pages['index.html']!, 'footer'), reason: name);
      final current = RegExp('href="([^"]*)" aria-current="page"').allMatches(page);
      expect(current.map((match) => match[1]), switch (name) {
        'index.html' => ['/'],
        'privacy.html' || 'feedback.html' || 'thanks.html' || '404.html' => isEmpty,
        _ => ['/$name'],
      }, reason: name);
    }
  });

  test('the form for feedback is the one that the app fills in', () {
    final form = RegExp('<form.*</form>', dotAll: true).firstMatch(pages['feedback.html']!)![0]!;
    final start = form.substring(0, form.indexOf('>'));
    final names = [
      for (final field in RegExp('<(?:input|select|textarea)[^>]*>').allMatches(form))
        attributes('name', field[0]).single,
    ];
    final sent = const FeedbackDraft().fields;
    expect(attributes('name', start), [sent['form-name']]);
    // Netlify adds this one.
    expect(names, unorderedEquals(sent.keys.where((name) => name != 'form-name')));
    expect(attributes('netlify-honeypot', start), ['bot-field']);
    expect(start, allOf(contains('data-netlify="true"'), contains('method="post"')));
    expect(feedbackAddress.host, Uri.parse(attributes('href', pages['feedback.html']).first).host);

    final target = attributes('action', start).single;
    expect(File('site$target').existsSync(), isTrue, reason: target);
    expect(File('netlify.toml').readAsStringSync(), contains("form-action 'self'"));
  });

  test('every download is part of a release', () {
    final downloads = RegExp('releases/latest/download/([^"]+)"')
        .allMatches(all)
        .map((match) => match[1]!)
        .toSet();
    final workflow = File('.github/workflows/ci.yml').readAsStringSync();
    expect(downloads, hasLength(6));
    for (final name in downloads) {
      expect(workflow, contains('packages/$name'));
    }
  });

  test('every document that the pages link to is in the repository', () {
    final documents = RegExp('RookLab/blob/main/([^"#]+)')
        .allMatches(all)
        .map((match) => match[1]!);
    expect(documents, isNotEmpty);
    for (final path in documents) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('what the films say can be read, in the captions and below them', () {
    String words(Iterable<String> lines) => lines
        .join(' ')
        .replaceAll(RegExp('<[^>]*>'), '')
        .replaceAll('’', "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final page = pages['index.html']!;
    for (final film in films) {
      final name = film.split('.').first;
      final captions = File('site/film/$name.vtt')
          .readAsLinesSync()
          .skip(1)
          .where((line) => !line.contains('-->'));
      expect(words(captions), endsWith('RookLab. Free, and open source.'));
      // The next text after the film is what it says.
      final below = RegExp(
        '</summary>(.*?)(?:<p class="credits">|</details>)',
        dotAll: true,
      ).firstMatch(page.substring(page.indexOf('/film/$name.vtt')))![1]!;
      expect(words([below]), words(captions), reason: name);
    }
  });

  test('the pages ask nothing of other sites, and run no scripts', () {
    expect(all, isNot(contains('<script')));
    expect(all, isNot(contains(RegExp(r'\son\w+="|javascript:'))));
    expect(loaded, everyElement(startsWith('/')));
  });
}
