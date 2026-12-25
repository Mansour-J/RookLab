import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/saved_text.dart';

import '../support/files.dart';

void main() {
  group('a file', () {
    late Directory folder;
    File file() => File('${folder.path}/text.json');
    Future<SavedText> open() => SavedText.open('text.json');

    setUp(() => folder = useTemporaryFolder());

    test('has nothing in it at first', () async {
      expect((await open()).initial, isNull);
      expect(folder.listSync(), isEmpty);
    });

    test('still has the text when it is opened again', () async {
      for (final text in ['Åse – Żuk ½–½ ♞', '', 'short', 'much longer than before']) {
        final saved = await open()
          ..save(() => text);
        await saved.flush();
        expect((await open()).initial, text);
      }
      expect(folder.listSync().map((entry) => entry.uri.pathSegments.last), ['text.json']);
    });

    test('keeps the old text if the new one cannot be written', () async {
      final reported = collectReportedErrors();
      final saved = await open()
        ..save(() => 'old');
      await saved.flush();
      // Something is in the way of the draft.
      final obstacle = Directory('${folder.path}/text.json.new')..createSync();
      saved.save(() => 'new');
      await saved.flush();
      expect(reported.single, isA<FileSystemException>());
      expect((await open()).initial, 'old');

      obstacle.deleteSync();
      saved.save(() => 'newer');
      await saved.flush();
      expect((await open()).initial, 'newer');
    });

    test('is empty if it cannot be read, which is reported', () async {
      final reported = collectReportedErrors();
      file().writeAsBytesSync([0xC3, 0x28, 0xFF]);
      final saved = await open();
      expect(saved.initial, isNull);
      expect(reported.single, isA<FileSystemException>());

      saved.save(() => 'good');
      await saved.flush();
      expect((await open()).initial, 'good');
    });
  });

  group('saving', () {
    testWidgets('waits a moment, and then only writes the last text', (tester) async {
      final written = <String>[];
      final saved = SavedText(write: (text) async => written.add(text));
      for (var i = 1; i <= 5; i++) {
        saved.save(() => i < 5 ? fail('This one is never needed.') : '$i');
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(written, isEmpty);
      await tester.pump(const Duration(milliseconds: 250));
      expect(written, ['5']);

      // It does not wait for the changes to end.
      for (var i = 0; i < 25; i++) {
        saved.save(() => 'change $i');
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(written, hasLength(greaterThan(4)));
      expect(written, hasLength(lessThan(8)));
      await saved.flush();
      expect(written.last, 'change 24');
    });

    test('happens at once when asked for, and only if there is something to save', () async {
      final written = <String>[];
      final saved = SavedText(write: (text) async => written.add(text));
      await saved.flush();
      expect(written, isEmpty);
      saved.save(() => 'text');
      await saved.flush();
      await saved.flush();
      expect(written, ['text']);
    });

    test('never writes two texts at a time', () async {
      final log = <String>[];
      final writes = <Completer<void>>[];
      final saved = SavedText(
        write: (text) async {
          log.add('start $text');
          final write = Completer<void>();
          writes.add(write);
          await write.future;
          log.add('end $text');
        },
      )..save(() => 'a');
      final first = saved.flush();
      saved.save(() => 'b');
      final second = saved.flush();
      saved.save(() => 'c');
      expect(log, ['start a']);
      writes.last.complete();
      await pumpEventQueue();
      expect(log, ['start a', 'end a', 'start c']);
      writes.last.complete();
      await (first, second).wait;
      expect(log, ['start a', 'end a', 'start c', 'end c']);
    });
  });
}
