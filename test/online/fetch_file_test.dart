import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';

/// A site that loses the connection after so many bytes of its answers as [parts] says. After those it answers as
/// it should.
class _UnreliableSite {
  _UnreliableSite(this.parts);

  static final content = List.generate(1000, (i) => i % 251);

  final List<int> parts;

  /// What was asked for each time. Null if that was the whole file.
  final asked = <String?>[];

  /// Called before a connection is lost.
  void Function()? onLoss;

  /// How it answers when somebody asks for the rest.
  (int, String) Function(int start) answer = (start) =>
      (HttpStatus.partialContent, 'bytes $start-999/1000');

  Future<void> call(HttpRequest request) async {
    final range = request.headers.value(HttpHeaders.rangeHeader);
    // Otherwise, a place in the file could be one in something that is packed.
    expect(request.headers.value(HttpHeaders.acceptEncodingHeader), 'identity');
    asked.add(range);
    final start = range == null ? 0 : int.parse(range.substring(6, range.length - 1));
    final (status, place) = start == 0 ? (HttpStatus.ok, null) : answer(start);
    if (parts.isEmpty) {
      final response = request.response
        ..statusCode = status
        ..contentLength = 1000 - start;
      if (place != null) response.headers.set(HttpHeaders.contentRangeHeader, place);
      response.add(content.sublist(start));
      return response.close();
    }
    final sent = parts.removeAt(0);
    final socket = await request.response.detachSocket(writeHeaders: false);
    if (sent > 0) {
      socket
        ..write('HTTP/1.1 $status OK\r\nContent-Length: ${1000 - start}\r\n')
        ..write(place == null ? '\r\n' : 'Content-Range: $place\r\n\r\n')
        ..add(content.sublist(start, start + sent));
    }
    await socket.flush();
    onLoss?.call();
    await socket.close();
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // Tests cannot use the internet otherwise, not even that of this computer.
  setUpAll(() => HttpOverrides.global = null);

  Future<Uri> serve(Future<void> Function(HttpRequest request) answer) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen(answer);
    return Uri.http('127.0.0.1:${server.port}', '/file');
  }

  Matcher failsWith(OnlineProblem problem) =>
      throwsA(isA<OnlineException>().having((it) => it.problem, 'problem', problem));

  test('gets a file', () async {
    final address = await serve((request) async {
      request.response.add(List.filled(100000, 7));
      await request.response.close();
    });
    final parts = await fetchFile(address).toList();
    expect([for (final part in parts) ...part], List.filled(100000, 7));
  });

  test('notices when the site does not have it', () async {
    final address = await serve((request) async {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    });
    await expectLater(fetchFile(address).drain<void>(), failsWith(OnlineProblem.siteFailed));
  });

  test('notices when the connection is lost in the middle', () async {
    final address = await serve((request) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      socket.write('HTTP/1.1 200 OK\r\nContent-Length: 1000\r\n\r\nonly this');
      await socket.flush();
      socket.destroy();
    });
    await expectLater(
      fetchFile(address, pauses: const []).drain<void>(),
      failsWith(OnlineProblem.notConnected),
    );
  });

  group('when the connection is lost,', () {
    /// Long enough for anything that would happen at once.
    Future<void> aMoment() => Future<void>.delayed(const Duration(milliseconds: 100));

    void leave() => [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(binding.handleAppLifecycleStateChanged);

    void comeBack() => [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);

    setUp(() => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));

    Future<List<int>> get(Uri address, {int attempts = 1}) async => [
      for (final part in await fetchFile(
        address,
        pauses: List.filled(attempts, Duration.zero),
      ).toList())
        ...part,
    ];

    test('it goes on where it was, as often as something arrives', () async {
      final site = _UnreliableSite([300, 200, 1]);
      final before = interruptions.value;
      expect(await get(await serve(site.call)), _UnreliableSite.content);
      expect(interruptions.value, before + 3);
      expect(site.asked, [null, 'bytes=300-', 'bytes=500-', 'bytes=501-']);
    });

    test('it gives up after some attempts without anything', () async {
      final site = _UnreliableSite([300, 0, 0, 0]);
      await expectLater(
        get(await serve(site.call), attempts: 2),
        failsWith(OnlineProblem.notConnected),
      );
      expect(site.asked, [null, 'bytes=300-', 'bytes=300-']);
    });

    test('it takes nothing but the rest', () async {
      for (final answer in [
        (HttpStatus.ok, 'bytes 300-999/1000'),
        (HttpStatus.partialContent, 'bytes 200-999/1000'),
        (HttpStatus.notFound, 'bytes 300-999/1000'),
      ]) {
        final site = _UnreliableSite([300])..answer = (_) => answer;
        await expectLater(get(await serve(site.call)), failsWith(OnlineProblem.siteFailed));
        expect(site.asked, hasLength(2));
      }
    });

    test('whoever has no connection at all hears of it at once', () async {
      final site = _UnreliableSite([0]);
      await expectLater(
        fetchFile(await serve(site.call)).drain<void>(),
        failsWith(OnlineProblem.notConnected),
      );
      expect(site.asked, [null]);
    });

    for (final before in [300, 0]) {
      test('it waits for a user who is elsewhere, with $before bytes', () async {
        // The system may need a moment to let the app have a connection again.
        final site = _UnreliableSite([before, 0])..onLoss = leave;
        final file = get(await serve(site.call), attempts: 2);
        await aMoment();
        expect(site.asked, [null]);
        site.onLoss = null;
        comeBack();
        expect(await file, _UnreliableSite.content);
        final rest = before == 0 ? null : 'bytes=300-';
        expect(site.asked, [null, rest, rest]);
      });
    }
  });
}
