import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/small_file.dart';
import 'package:rooklab/online/online_game.dart';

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
