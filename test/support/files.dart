import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// Gives the app an empty folder for its data, which goes away with the test.
Directory useTemporaryFolder() {
  final directory = Directory.systemTemp.createTempSync('rooklab_test_');
  final original = PathProviderPlatform.instance;
  PathProviderPlatform.instance = _FakePathProvider(directory);
  addTearDown(() {
    PathProviderPlatform.instance = original;
    directory.deleteSync(recursive: true);
  });
  return directory;
}

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.directory);

  final Directory directory;

  @override
  Future<String?> getApplicationSupportPath() async => directory.path;

  @override
  Future<String?> getApplicationCachePath() async => '${directory.path}/cache';
}

/// Collects the errors that the app reports. Otherwise they would make the test fail.
///
/// Not for tests of widgets. Those need `FlutterError.onError` themselves, and have
/// [WidgetTester.takeException] instead.
List<Object> collectReportedErrors() {
  final reported = <Object>[];
  final original = FlutterError.onError;
  FlutterError.onError = (details) => reported.add(details.exception);
  addTearDown(() => FlutterError.onError = original);
  return reported;
}
