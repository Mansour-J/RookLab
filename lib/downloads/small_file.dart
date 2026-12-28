import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/online/online_game.dart' show OnlineException, OnlineProblem;
import 'package:rooklab/online/web.dart';

typedef GetSmallFile = Future<Uint8List> Function(
  Uri address, {
  required int bytes,
  required String sha256Sum,
});

/// [getSmallFile] with the internet. Tests replace it.
final getSmallFileProvider = Provider<GetSmallFile>((ref) {
  final getBytes = ref.watch(getBytesProvider);
  return (address, {required bytes, required sha256Sum}) =>
      getSmallFile(getBytes, address, bytes: bytes, sha256Sum: sha256Sum);
});

/// Downloads a file that fits in memory, and makes sure that it is the right one. Throws a
/// [DownloadException] if it cannot be had.
Future<Uint8List> getSmallFile(
  GetBytes getBytes,
  Uri address, {
  required int bytes,
  required String sha256Sum,
}) async {
  final Uint8List file;
  try {
    file = await getBytes(address, accept: '*/*');
  } on OnlineException catch (error) {
    throw DownloadException(
      error.problem == OnlineProblem.notConnected
          ? DownloadProblem.notConnected
          : DownloadProblem.siteFailed,
    );
  }
  if (file.length != bytes || '${sha256.convert(file)}' != sha256Sum) {
    throw const DownloadException(DownloadProblem.wrongFile);
  }
  return file;
}
