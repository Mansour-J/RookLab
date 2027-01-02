import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';

void main() {
  late HttpServer server;
  late Web web;
  late List<Duration> waits;
  late List<String> told;
  late FutureOr<void> Function(HttpRequest request, int number) answer;
  var requests = 0;

  // Tests cannot use the internet otherwise, not even that of this computer.
  setUpAll(() => HttpOverrides.global = null);

  setUp(() async {
    requests = 0;
    waits = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await answer(request, ++requests);
      await request.response.close();
    });
    told = [];
    web = Web(
      client: HttpClient(),
      wait: (time) async => waits.add(time),
      onAnswer: (address, status, _) => told.add('${address.path} $status'),
    );
  });
  tearDown(() async {
    web.close();
    await server.close(force: true);
  });

  Future<String> get() => web.getText(Uri.parse('http://127.0.0.1:${server.port}/games'));
  Matcher fails(OnlineProblem problem) =>
      throwsA(isA<OnlineException>().having((it) => it.problem, 'problem', problem));

  test('says which program asks, and nothing about the user', () async {
    late HttpHeaders headers;
    answer = (request, _) {
      headers = request.headers;
      request.response.add(utf8.encode('Müller'));
    };
    expect(await get(), 'Müller');
    expect(headers.value('user-agent'), startsWith('RookLab (+https://'));
    expect(headers['cookie'], isNull);
  });

  test('waits as long as it is told to, and tries again', () async {
    answer = (request, number) {
      if (number > 1) return request.response.write('ok');
      request.response
        ..statusCode = 429
        ..headers.set('retry-after', '7');
    };
    expect(await get(), 'ok');
    expect(waits, [const Duration(seconds: 7)]);
    expect(told, ['/games 429', '/games 200']);
  });

  test('gives up when it would take too long, or after three attempts', () async {
    answer = (request, _) => request.response
      ..statusCode = 429
      ..headers.set('retry-after', '3600');
    await expectLater(get(), fails(OnlineProblem.tooManyRequests));
    expect(requests, 1);

    answer = (request, _) => request.response.statusCode = 503;
    await expectLater(get(), fails(OnlineProblem.siteFailed));
    expect(requests, 4);
  });

  test('tells a missing player from a missing connection', () async {
    answer = (request, _) => request.response.statusCode = 404;
    await expectLater(get(), fails(OnlineProblem.noSuchPlayer));
    final address = Uri.parse('http://127.0.0.1:${server.port}');
    await server.close(force: true);
    await expectLater(web.getText(address), fails(OnlineProblem.notConnected));
    expect(told, ['/games 404', ' null']);
  });

  test('asks one thing at a time, also after a failure', () async {
    var open = 0;
    var most = 0;
    answer = (request, number) async {
      open++;
      if (open > most) most = open;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      open--;
      if (number == 1) request.response.statusCode = 404;
    };
    final first = expectLater(get(), fails(OnlineProblem.noSuchPlayer));
    await Future.wait([first, get(), get()]);
    expect(most, 1);
  });

  group('a form', () {
    const fields = {
      'form-name': 'feedback',
      'message': 'Grüße & Küsse:\n\n1 + 1 = 2, 100 % ♞\r\n',
      'email': '',
    };
    Future<void> send() => web.sendForm(Uri.parse('http://127.0.0.1:${server.port}/'), fields);

    test('arrives as it was written', () async {
      late String method;
      late String? type;
      late String body;
      answer = (request, _) async {
        method = request.method;
        type = request.headers.contentType?.mimeType;
        body = await utf8.decodeStream(request);
      };
      await send();
      expect(method, 'POST');
      expect(type, 'application/x-www-form-urlencoded');
      expect(Uri.splitQueryString(body), fields);
    });

    for (final status in [404, 500, 301]) {
      test('is not delivered if the answer is $status, and not sent again', () async {
        answer = (request, _) => request.response
          ..statusCode = status
          ..headers.set('location', '/thanks.html');
        await expectLater(send(), fails(OnlineProblem.siteFailed));
        expect(requests, 1);
        expect(waits, isEmpty);
      });
    }

    for (final status in [204, 302, 303]) {
      test('is delivered if the answer is $status, which is not followed', () async {
        answer = (request, _) => request.response
          ..statusCode = status
          ..headers.set('location', '/thanks.html');
        await send();
        // Another request would have arrived before this one.
        answer = (_, _) {};
        await get();
        expect(requests, 2);
      });
    }

    test('says if there is no connection', () async {
      final address = Uri.parse('http://127.0.0.1:${server.port}');
      await server.close(force: true);
      await expectLater(web.sendForm(address, fields), fails(OnlineProblem.notConnected));
    });

    test('does not wait for what is being loaded', () async {
      final isSent = Completer<void>();
      answer = (request, _) async {
        if (request.method == 'GET') await isSent.future;
      };
      final loading = get();
      await send();
      isSent.complete();
      await loading;
    });
  });

  group('data', () {
    Future<WebAnswer> send([Map<String, String> headers = const {}]) =>
        web.sendJson(Uri.parse('http://127.0.0.1:${server.port}/events'), {
          'batch': ['Grüße', 1, true, null],
        }, headers: headers);

    test('arrive as they are, and with nothing about the user', () async {
      late HttpRequest received;
      late String body;
      answer = (request, _) async {
        received = request;
        body = await utf8.decodeStream(request);
        request.response.add(utf8.encode('{"results": "Grüße"}'));
      };
      expect(await send({'PostHog-Attempt': '1'}), (
        status: 200,
        text: '{"results": "Grüße"}',
        retryAfter: null,
      ));
      expect(received.method, 'POST');
      expect(received.uri.path, '/events');
      expect(jsonDecode(body), {
        'batch': ['Grüße', 1, true, null],
      });
      final sent = <String, String>{};
      received.headers.forEach((name, values) => sent[name] = values.join(', '));
      expect(sent.keys.toSet(), {
        'accept-encoding',
        'content-length',
        'content-type',
        'host',
        'posthog-attempt',
        'user-agent',
      });
      expect(sent['content-type'], 'application/json; charset=utf-8');
      expect(sent['posthog-attempt'], '1');
      expect(sent['user-agent'], startsWith('RookLab (+https://'));
    });

    for (final status in [302, 400, 429, 503]) {
      test('are sent once, even if the answer is $status', () async {
        answer = (request, _) => request.response
          ..statusCode = status
          ..headers.set('retry-after', '7')
          ..headers.set('location', '/elsewhere');
        final got = await send();
        expect((got.status, got.retryAfter), (status, const Duration(seconds: 7)));
        expect(requests, 1);
        expect(waits, isEmpty);
      });
    }

    test('say if there is no connection', () async {
      final address = Uri.parse('http://127.0.0.1:${server.port}');
      await server.close(force: true);
      await expectLater(web.sendJson(address, <Object>[]), fails(OnlineProblem.notConnected));
    });
  });
}
