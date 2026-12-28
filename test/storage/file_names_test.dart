import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/files.dart';

import '../support/files.dart';

/// Answers that the file should go to [place].
class _SaveDialog extends FileSelectorPlatform {
  _SaveDialog(this.place);

  final String place;

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async => FileSaveLocation(place);
}

void main() {
  for (final name in ['Anna vs. Bob', 'Round 1.5']) {
    test('what comes after the dot in "$name" is not the end of a file name', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final folder = useTemporaryFolder();
      final original = FileSelectorPlatform.instance;
      FileSelectorPlatform.instance = _SaveDialog('${folder.path}${Platform.pathSeparator}$name');
      addTearDown(() => FileSelectorPlatform.instance = original);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(saveFileProvider)('Anna - Bob.pgn', Uint8List.fromList([1]));
      expect(folder.listSync().map((it) => it.uri.pathSegments.last), ['$name.pgn']);
    });
  }
}
