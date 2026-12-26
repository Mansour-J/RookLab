import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';

void main() {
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
    await expectLater(fetchFile(address).drain<void>(), failsWith(OnlineProblem.notConnected));
  });
}
