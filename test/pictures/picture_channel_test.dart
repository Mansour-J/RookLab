import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/scanner/picture.dart';

import '../support/pictures.dart';

const _system = MethodChannel('app.rooklab/pictures');
const _pictures = PictureChannel();

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  /// What the app has asked the system for.
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) answer) =>
      binding.defaultBinaryMessenger.setMockMethodCallHandler(_system, (call) async {
        calls.add(call);
        return answer(call);
      });

  setUp(calls.clear);
  tearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(_system, null));

  test('a picture on the clipboard is its content, or a file', () async {
    final folder = Directory.systemTemp.createTempSync('rooklab');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/picture.png')..writeAsBytesSync([4, 5, 6]);

    answer((_) => null);
    expect(await _pictures.paste(), isNull);
    answer(
      (_) => {
        'bytes': Uint8List.fromList([1, 2, 3]),
      },
    );
    expect(await _pictures.paste(), [1, 2, 3]);
    answer((_) => {'path': file.path});
    expect(await _pictures.paste(), [4, 5, 6]);
    expect(await _pictures.take(), [4, 5, 6]);
    expect(calls.map((it) => it.method), ['paste', 'paste', 'paste', 'take']);
    expect(file.existsSync(), isTrue, reason: 'it belongs to the user');
  });

  test('a film is not read', () async {
    final folder = Directory.systemTemp.createTempSync('rooklab');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/film.mp4');
    final writer = file.openSync(mode: FileMode.write)..truncateSync(201 * 1024 * 1024);
    writer.closeSync();
    answer((_) => {'path': file.path});
    expect(await _pictures.take(), isEmpty);
  });

  testWidgets('a picture is copied and shared as a PNG', (tester) async {
    final png = await pictureOf(tester, const []);
    answer((call) => call.method == 'copy' ? true : null);
    expect(await tester.runAsync(() => _pictures.copy(png)), isTrue);
    await _pictures.share(png, name: 'position.png');
    final [copy, share] = calls;
    expect((copy.arguments as Map)['png'], png);
    // This is what Windows needs as well.
    expect((copy.arguments as Map)['width'], Platform.isWindows ? 400 : isNull);
    expect(share.arguments, {'png': png, 'name': 'position.png'});

    answer((_) => null);
    expect(await tester.runAsync(() => _pictures.copy(png)), isFalse);
  });

  testWidgets('a large screen is made smaller, and has its own colours', (tester) async {
    const width = 4096;
    const height = 1000;
    final pixels = Uint8List(width * height * 4);
    for (var i = 0; i < pixels.length; i += 4) {
      pixels.setAll(i, const [10, 20, 30, 255]);
    }
    answer(
      (_) => [
        {'width': width, 'height': height, 'pixels': pixels},
        {
          'width': 1,
          'height': 1,
          'pixels': Uint8List.fromList(const [40, 50, 60, 255]),
        },
      ],
    );
    final screens = (await tester.runAsync(_pictures.captureScreens))!;
    expect(screens.map((it) => (it.width, it.height)), [(Picture.longestSide, 500), (1, 1)]);
    expect(screens.first.pixels.take(4), [30, 20, 10, 255]);
    expect(screens.last.pixels, [60, 50, 40, 255]);

    answer((_) => null);
    expect(await _pictures.captureScreens(), isEmpty);
  });

  test('the system says when a picture has arrived', () async {
    var arrivals = 0;
    Future<void> say(String method) => binding.defaultBinaryMessenger.handlePlatformMessage(
      _system.name,
      _system.codec.encodeMethodCall(MethodCall(method)),
      (_) {},
    );
    _pictures.listen(() => arrivals++);
    await say('arrive');
    await say('something else');
    expect(arrivals, 1);
    _pictures.listen(null);
    await say('arrive');
    expect(arrivals, 1);
  });
}
