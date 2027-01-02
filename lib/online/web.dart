import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, ValueNotifier, WidgetsBinding, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/online/online_game.dart';

/// Gets a text from the web. Throws an [OnlineException] if that is not possible.
typedef GetText = Future<String> Function(Uri address, {String accept});

/// Gets something else than a text, in the same way.
typedef GetBytes = Future<Uint8List> Function(Uri address, {String accept});

/// Sends the fields of a form. Throws an [OnlineException] unless the site has taken them.
typedef SendForm = Future<void> Function(Uri address, Map<String, String> fields);

/// What a site says to something that was sent, and how long it wants to be left alone, if it says so.
typedef WebAnswer = ({int status, String text, Duration? retryAfter});

/// Sends data. The answer can be that the site does not want them. Throws an [OnlineException] if there is
/// none.
typedef SendJson = Future<WebAnswer> Function(
  Uri address,
  Object json, {
  Map<String, String> headers,
});

/// Hears what a site says to each attempt to get something from it or to send it a form: its [status], or null if it
/// has not answered, and how much [time] that took. The app overrides it.
typedef OnAnswer = void Function(Uri address, int? status, Duration time);

final onAnswerProvider = Provider<OnAnswer>((ref) => (_, _, _) {});

/// The only thing in the app that uses the internet.
final _webProvider = Provider<Web>((ref) {
  final web = Web(onAnswer: ref.watch(onAnswerProvider));
  ref.onDispose(web.close);
  return web;
});

final getTextProvider = Provider<GetText>((ref) => ref.watch(_webProvider).getText);

final getBytesProvider = Provider<GetBytes>((ref) => ref.watch(_webProvider).getBytes);

final sendFormProvider = Provider<SendForm>((ref) => ref.watch(_webProvider).sendForm);

final sendJsonProvider = Provider<SendJson>((ref) => ref.watch(_webProvider).sendJson);

/// Gets a large file bit by bit. Whoever stops listening ends it.
typedef FetchFile = Stream<List<int>> Function(Uri address);

/// Whether nobody on the way could have changed the answer. Files are often kept at another place than the
/// one that was asked, but that must be as safe.
bool _staysSafe(Uri address, HttpClientResponse response) =>
    !address.isScheme('https') ||
    response.redirects.every((it) => !it.location.hasScheme || it.location.isScheme('https'));

/// Whether this is what was asked for. A site may also send the whole file again.
bool _beginsAt(int start, HttpClientResponse response) => start == 0
    ? response.statusCode == HttpStatus.ok
    : response.statusCode == HttpStatus.partialContent &&
          (response.headers.value(HttpHeaders.contentRangeHeader) ?? '').startsWith(
            'bytes $start-',
          );

/// How often a large file had to go on after the connection was lost, since the app was started.
final interruptions = ValueNotifier(0);

/// How long a download may stand still.
const _patience = Duration(seconds: 30);

/// How long to wait before each attempt to get the rest of a file. If nothing arrives after the last one, there
/// is no connection.
const _pauses = [
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 4),
  Duration(seconds: 8),
];

/// Throws an [OnlineException] if the file cannot be had.
///
/// If the connection is lost in the middle, this goes on where it was. That happens often on phones: a few
/// seconds after the user has turned to another app, or the screen has gone dark, the system closes all
/// connections. Then this waits until the user is back.
Stream<List<int>> fetchFile(
  Uri address, {
  @visibleForTesting List<Duration> pauses = _pauses,
}) async* {
  var received = 0;
  var wasAway = false;
  var attempts = 0;
  while (true) {
    try {
      await for (final bytes in _fetchFrom(address, received)) {
        received += bytes.length;
        attempts = 0;
        yield bytes;
      }
      return;
    } on OnlineException catch (error) {
      if (error.problem != OnlineProblem.notConnected) rethrow;
      if (await _waitForUser()) {
        wasAway = true;
        attempts = 0;
      } else if (attempts == pauses.length || (received == 0 && !wasAway)) {
        // Whoever has no connection at all hears of it at once.
        rethrow;
      }
    }
    interruptions.value++;
    await Future<void>.delayed(pauses[attempts++]);
  }
}

/// If the user has turned away from the app on a phone, this waits until they are back, and returns true. On
/// computers an app is never paused, and keeps its connections.
Future<bool> _waitForUser() async {
  if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) return false;
  final isBack = Completer<void>();
  final listener = AppLifecycleListener(onShow: isBack.complete);
  await isBack.future;
  listener.dispose();
  return true;
}

/// The file from the byte at [start] on.
Stream<List<int>> _fetchFrom(Uri address, int start) async* {
  final web = Web();
  try {
    final request = await web._client.getUrl(address).timeout(_patience);
    // Not packed for the way, or [start] would be a place in something else.
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    if (start > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-');
    final response = await request.close().timeout(_patience);
    if (!_beginsAt(start, response) || !_staysSafe(address, response)) {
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
  Web({HttpClient? client, Future<void> Function(Duration)? wait, this._onAnswer})
    : _client = client ?? HttpClient(),
      _wait = wait ?? Future<void>.delayed {
    _client
      ..connectionTimeout = const Duration(seconds: 15)
      // Says which program asks, and nothing about who uses it.
      ..userAgent = 'RookLab (+https://github.com/Mansour-J/RookLab)';
  }

  final HttpClient _client;
  final Future<void> Function(Duration) _wait;
  final OnAnswer? _onAnswer;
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

  /// Tries only once, because a second attempt could deliver the same thing twice.
  Future<void> sendForm(Uri address, Map<String, String> fields) async {
    final body = [
      for (final MapEntry(:key, :value) in fields.entries)
        '${Uri.encodeQueryComponent(key)}=${Uri.encodeQueryComponent(value)}',
    ].join('&');
    final status = await _noting(
      address,
      _post(
        address,
        utf8.encode(body),
        ContentType('application', 'x-www-form-urlencoded'),
        read: (response) {
          unawaited(response.listen(null).cancel());
          return response.statusCode;
        },
      ),
      statusOf: (status) => status,
    );
    switch (status) {
      case >= 200 && < 300 || HttpStatus.found || HttpStatus.seeOther:
        return;
      default:
        throw const OnlineException(OnlineProblem.siteFailed);
    }
  }

  /// Tries only once as well. When to try again is up to whoever has something to send.
  Future<WebAnswer> sendJson(Uri address, Object json, {Map<String, String> headers = const {}}) =>
      _post(
        address,
        utf8.encode(jsonEncode(json)),
        ContentType.json,
        headers: headers,
        read: (response) async => (
          status: response.statusCode,
          text: await const Utf8Decoder(allowMalformed: true).bind(response).join(),
          retryAfter: _pauseIn(response),
        ),
      );

  Future<T> _post<T>(
    Uri address,
    Uint8List body,
    ContentType type, {
    Map<String, String> headers = const {},
    required FutureOr<T> Function(HttpClientResponse response) read,
  }) async {
    HttpClientRequest? request;
    try {
      request = await _client.postUrl(address).timeout(_patience);
      headers.forEach(request.headers.set);
      request
        // A page to go on to is an answer too, and nobody would read it here.
        ..followRedirects = false
        ..headers.contentType = type
        ..contentLength = body.length
        ..add(body);
      final response = await request.close().timeout(_patience);
      return await Future.sync(() => read(response)).timeout(_patience);
    } on IOException {
      throw const OnlineException(OnlineProblem.notConnected);
    } on TimeoutException {
      // Or it could still arrive after the user has heard that it did not.
      request?.abort();
      throw const OnlineException(OnlineProblem.notConnected);
    }
  }

  Future<Uint8List> _try(Uri address, String accept) async {
    for (var attempt = 1; ; attempt++) {
      final Duration pause;
      final OnlineProblem problem;
      try {
        final (:status, :bytes, :retryAfter) = await _noting(
          address,
          _ask(address, accept).timeout(_patience),
          statusOf: (answer) => answer.status,
        );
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

  /// Tells what has become of this [attempt].
  Future<T> _noting<T>(
    Uri address,
    Future<T> attempt, {
    required int Function(T answer) statusOf,
  }) async {
    final time = clock.stopwatch()..start();
    final T answer;
    try {
      answer = await attempt;
    } on Exception {
      _onAnswer?.call(address, null, time.elapsed);
      rethrow;
    }
    _onAnswer?.call(address, statusOf(answer), time.elapsed);
    return answer;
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
    return (status: response.statusCode, bytes: bytes.takeBytes(), retryAfter: _pauseIn(response));
  }

  /// How long the site wants to be left alone, if it says so.
  static Duration? _pauseIn(HttpClientResponse response) =>
      switch (int.tryParse(response.headers.value(HttpHeaders.retryAfterHeader) ?? '')) {
        final seconds? => Duration(seconds: seconds),
        null => null,
      };
}
