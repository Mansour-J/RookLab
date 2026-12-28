import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/small_file.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';

void main() {
  final right = utf8.encode('1. e4 e5 *');
  final address = Uri.https('example.org', '/book.pgn');

  Future<List<int>> get(List<int> answer) => getSmallFile(
    (_, {accept = ''}) async => utf8.encode(utf8.decode(answer)),
    address,
    bytes: right.length,
    sha256Sum: '${sha256.convert(right)}',
  );

  Matcher failsWith(DownloadProblem problem) =>
      throwsA(isA<DownloadException>().having((it) => it.problem, 'problem', problem));

  test('gives the file if it is the right one', () async => expect(await get(right), right));

  test('the app gets it from the internet', () async {
    final asked = <Uri>[];
    final container = ProviderContainer(
      overrides: [
        getBytesProvider.overrideWithValue((it, {accept = ''}) async {
          asked.add(it);
          return right;
        }),
      ],
    );
    addTearDown(container.dispose);
    final get = container.read(getSmallFileProvider);
    final sum = '${sha256.convert(right)}';
    expect(await get(address, bytes: right.length, sha256Sum: sum), right);
    expect(asked, [address]);
    await expectLater(
      get(address, bytes: right.length + 1, sha256Sum: sum),
      failsWith(DownloadProblem.wrongFile),
    );
  });

  test('refuses another file, even one of the same length', () async {
    await expectLater(get(utf8.encode('1. d4 d5 *')), failsWith(DownloadProblem.wrongFile));
    await expectLater(get(utf8.encode('Not found')), failsWith(DownloadProblem.wrongFile));
  });

  test('says what went wrong on the way', () async {
    for (final (online, problem) in [
      (OnlineProblem.notConnected, DownloadProblem.notConnected),
      (OnlineProblem.siteFailed, DownloadProblem.siteFailed),
    ]) {
      await expectLater(
        getSmallFile(
          (_, {accept = ''}) async => throw OnlineException(online),
          address,
          bytes: 1,
          sha256Sum: '',
        ),
        failsWith(problem),
      );
    }
  });
}
