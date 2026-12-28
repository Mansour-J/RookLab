import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';

/// Answers every request, after it was sent on to [redirects].
class _Client extends Fake implements HttpClient {
  _Client(this.redirects);

  final List<String> redirects;

  @override
  Duration? connectionTimeout;

  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _Request(redirects);

  @override
  void close({bool force = false}) {}
}

class _Request extends Fake implements HttpClientRequest {
  _Request(this._redirects);

  final List<String> _redirects;

  @override
  final headers = _Headers();

  @override
  Future<HttpClientResponse> close() async => _Response(_redirects);
}

class _Headers extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  String? value(String name) => null;
}

class _Response extends StreamView<List<int>> implements HttpClientResponse {
  _Response(List<String> redirects)
    : redirects = [for (final address in redirects) _Redirect(Uri.parse(address))],
      super(Stream.value([111, 107]));

  @override
  final List<RedirectInfo> redirects;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  final headers = _Headers();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Redirect extends Fake implements RedirectInfo {
  _Redirect(this.location);

  @override
  final Uri location;
}

void main() {
  final address = Uri.https('example.org', '/file');
  final isRefused = throwsA(
    isA<OnlineException>().having((it) => it.problem, 'problem', OnlineProblem.siteFailed),
  );

  Future<String> getText(List<String> redirects) =>
      Web(client: _Client(redirects)).getText(address);

  Future<List<int>> fetch(List<String> redirects) => HttpOverrides.runZoned(
    () async => [for (final part in await fetchFile(address).toList()) ...part],
    createHttpClient: (_) => _Client(redirects),
  );

  test('an answer may come from another place that is as safe', () async {
    for (final redirects in [
      <String>[],
      ['https://files.example.com/file'],
      ['/another', 'https://files.example.com/file'],
    ]) {
      expect(await getText(redirects), 'ok');
      expect(await fetch(redirects), [111, 107]);
    }
  });

  test('an answer is refused if anybody on the way could have changed it', () async {
    for (final redirects in [
      ['http://files.example.com/file'],
      // It ends at a safe place, but was not always safe.
      ['http://example.org/file', 'https://example.org/file'],
    ]) {
      await expectLater(getText(redirects), isRefused);
      await expectLater(fetch(redirects), isRefused);
    }
  });

  test('the app asks the real internet for texts and files', () async {
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.write(request.uri.path);
      await request.response.close();
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    Uri at(String path) => Uri.http('127.0.0.1:${server.port}', path);
    expect(await container.read(getTextProvider)(at('/text')), '/text');
    expect(await container.read(getBytesProvider)(at('/bytes')), '/bytes'.codeUnits);
  });

  test('a report of an error says what the problem was', () {
    expect('${const OnlineException(OnlineProblem.tooManyRequests)}', contains('tooManyRequests'));
  });
}
