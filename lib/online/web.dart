import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/online/online_game.dart';

/// Gets a text from the web. Throws an [OnlineException] if that is not possible.
typedef GetText = Future<String> Function(Uri address, {String accept});

/// Gets something else than a text, in the same way.
typedef GetBytes = Future<Uint8List> Function(Uri address, {String accept});

/// The only thing in the app that uses the internet.
final _webProvider = Provider<Web>((ref) {
  final web = Web();
  ref.onDispose(web.close);
  return web;
});

final getTextProvider = Provider<GetText>((ref) => ref.watch(_webProvider).getText);

final getBytesProvider = Provider<GetBytes>((ref) => ref.watch(_webProvider).getBytes);

/// Gets a large file bit by bit. Whoever stops listening ends it.
typedef FetchFile = Stream<List<int>> Function(Uri address);

/// Whether nobody on the way could have changed the answer. Files are often kept at another place than the
/// one that was asked, but that must be as safe.
bool _staysSafe(Uri address, HttpClientResponse response) =>
    !address.isScheme('https') ||
    response.redirects.every((it) => !it.location.hasScheme || it.location.isScheme('https'));

/// How long a download may stand still.
const _patience = Duration(seconds: 30);

/// Throws an [OnlineException] if the file cannot be had.
Stream<List<int>> fetchFile(Uri address) async* {
  final web = Web();
  try {
    final request = await web._client.getUrl(address).timeout(_patience);
    final response = await request.close().timeout(_patience);
    if (response.statusCode != HttpStatus.ok || !_staysSafe(address, response)) {
      throw const OnlineException(OnlineProblem.siteFailed);
    }
    // Not `yield*`, which passes on errors without throwing them here.
    await for (final bytes in response.timeout(_patience)) {
      yield bytes;
    }
  } on IOException {
    throw const OnlineException(OnlineProblem.notConnected);
  } on TimeoutException {
    throw const OnlineException(OnlineProblem.notConnected);
  } finally {
    web.close();
  }
}

/// Both sites ask for one request at a time, and for a pause when they say so.
class Web {
  Web({HttpClient? client, Future<void> Function(Duration)? wait})
    : _client = client ?? HttpClient(),
      _wait = wait ?? Future<void>.delayed {
    _client
      ..connectionTimeout = const Duration(seconds: 15)
      // Says which program asks, and nothing about who uses it.
      ..userAgent = 'RookLab (+https://github.com/Mansour-J/RookLab)';
  }

  final HttpClient _client;
  final Future<void> Function(Duration) _wait;
  Future<void> _last = Future.value();

  static const _attempts = 3;
  static const _patience = Duration(seconds: 60);

  void close() => _client.close(force: true);

  Future<String> getText(Uri address, {String accept = 'application/json'}) async =>
      utf8.decode(await getBytes(address, accept: accept), allowMalformed: true);

  Future<Uint8List> getBytes(Uri address, {String accept = '*/*'}) {
    final answer = _last.then((_) => _try(address, accept));
    _last = answer.then((_) {}, onError: (_) {});
    return answer;
  }

  Future<Uint8List> _try(Uri address, String accept) async {
    for (var attempt = 1; ; attempt++) {
      final Duration pause;
      final OnlineProblem problem;
      try {
        final (:status, :bytes, :retryAfter) = await _ask(address, accept).timeout(_patience);
        switch (status) {
          case HttpStatus.ok:
            return bytes;
          case HttpStatus.notFound || HttpStatus.gone:
            throw const OnlineException(OnlineProblem.noSuchPlayer);
          case HttpStatus.tooManyRequests:
            problem = OnlineProblem.tooManyRequests;
            pause = retryAfter ?? const Duration(seconds: 20);
          case >= 500:
            problem = OnlineProblem.siteFailed;
            pause = Duration(seconds: attempt);
          default:
            throw const OnlineException(OnlineProblem.siteFailed);
        }
      } on IOException {
        throw const OnlineException(OnlineProblem.notConnected);
      } on TimeoutException {
        throw const OnlineException(OnlineProblem.notConnected);
      }
      // Nobody waits for minutes in front of a list.
      if (attempt == _attempts || pause > _patience) throw OnlineException(problem);
      await _wait(pause);
    }
  }

  Future<({int status, Uint8List bytes, Duration? retryAfter})> _ask(
    Uri address,
    String accept,
  ) async {
    final request = await _client.getUrl(address);
    request.headers.set(HttpHeaders.acceptHeader, accept);
    final response = await request.close();
    if (!_staysSafe(address, response)) throw const OnlineException(OnlineProblem.siteFailed);
    final bytes = BytesBuilder(copy: false);
    await response.forEach(bytes.add);
    final seconds = int.tryParse(response.headers.value(HttpHeaders.retryAfterHeader) ?? '');
    return (
      status: response.statusCode,
      bytes: bytes.takeBytes(),
      retryAfter: seconds == null ? null : Duration(seconds: seconds),
    );
  }
}
