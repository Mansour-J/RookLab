import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/pictures/scan_page.dart';
import 'package:rooklab/scanner/open_picture.dart';

import '../support/app.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const system = MethodChannel('app.rooklab/pictures');

  /// Pastes when [answer] is what the system says, and returns what was opened.
  Future<(bool, List<Uint8List>)> paste(Object? Function() answer) async {
    messenger.setMockMethodCallHandler(system, (_) async => answer());
    addTearDown(() => messenger.setMockMethodCallHandler(system, null));
    final opened = <Uint8List>[];
    final container = ProviderContainer(
      overrides: [openPictureProvider.overrideWithValue(opened.add)],
    );
    addTearDown(container.dispose);
    return (await container.read(openPastedPictureProvider)(), opened);
  }

  test('a picture on the clipboard is opened, unless there is a text', () async {
    final clipboard = FakeClipboard(messenger);
    final picture = Uint8List.fromList([1, 2, 3]);
    final (isOpen, opened) = await paste(() => {'bytes': picture});
    expect(isOpen, isTrue);
    expect(opened, [picture]);

    clipboard.text = '1. e4 e5';
    final (isOpenToo, openedToo) = await paste(() => {'bytes': picture});
    expect(isOpenToo, isFalse);
    expect(openedToo, isEmpty);
  });

  test('whatever cannot be read is no picture', () async {
    FakeClipboard(messenger);
    final gone = '${Directory.systemTemp.path}/rooklab-${DateTime.now().microsecondsSinceEpoch}';
    for (final answer in <Object? Function()>[
      () => null,
      () => throw PlatformException(code: 'another program has it'),
      () => {'path': gone},
    ]) {
      final (isOpen, opened) = await paste(answer);
      expect(isOpen, isFalse);
      expect(opened, isEmpty);
    }
  });
}
