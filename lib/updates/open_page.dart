import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/updates/android_installer.dart' show updatesChannel;

/// Opens a page in the browser: one of RookLab, or one where the user can go on with a position. Returns whether that
/// worked. Tests replace it.
final openPageProvider = Provider<Future<bool> Function(Uri page)>((ref) => _openPage);

const _hosts = {
  'github.com',
  'rooklab.mansour.co.nz',
  'lichess.org',
  'www.chess.com',
  'www.youtube.com',
};

Future<bool> _openPage(Uri page) async {
  // What is opened this way could also be a program.
  if (!page.isScheme('https') || !_hosts.contains(page.host)) return false;
  try {
    if (Platform.isWindows) {
      final windows = Platform.environment['SystemRoot'];
      // No shell, which would understand some characters in another way.
      final result = await Process.run('$windows\\System32\\rundll32.exe', [
        'url.dll,FileProtocolHandler',
        '$page',
      ]);
      return result.exitCode == 0;
    }
    if (Platform.isLinux) {
      final opening = await Process.start('xdg-open', [
        '$page',
      ], mode: ProcessStartMode.inheritStdio);
      // Some systems wait until the browser is closed.
      final code = await opening.exitCode.timeout(const Duration(seconds: 3), onTimeout: () => 0);
      return code == 0;
    }
    return await updatesChannel.invokeMethod<bool>('open', {'address': '$page'}) ?? false;
  } on ProcessException {
    return false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
