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
    web = Web(client: HttpClient(), wait: (time) async => waits.add(time));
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
}
