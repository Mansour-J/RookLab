import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/updates/android_installer.dart';
import 'package:rooklab/updates/open_page.dart';

void main() {
  for (final address in [
    'http://github.com/Mansour-J/RookLab',
    'https://example.com/',
    // They only look like ours.
    'https://github.com.example.com/',
    'https://github.com@example.com/',
    'https://example.com/github.com',
    'https://api.github.com/',
    'https://www.rooklab.mansour.co.nz/',
    'file:///rooklab-nothing',
    'file://github.com/rooklab-nothing',
    'rooklab-nothing://github.com/',
    'javascript:nothing',
    'rooklab-nothing',
    '//github.com/',
    '',
  ]) {
    // The clock of this test stands still. So there would be no answer if a program were started, and a false
    // one because there is no browser cannot be taken for a refusal.
    testWidgets('does not open "$address"', (tester) async {
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(updatesChannel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(updatesChannel, null));
      final container = ProviderContainer();
      addTearDown(container.dispose);

      bool? answer;
      container.read(openPageProvider)(Uri.parse(address)).then((it) => answer = it).ignore();
      await tester.pump();
      expect(answer, isFalse);
      expect(calls, isEmpty);
    });
  }
}
