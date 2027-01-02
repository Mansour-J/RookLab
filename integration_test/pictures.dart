import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/editor_board.dart';
import 'package:rooklab/features/scan/flat_board.dart';
import 'package:rooklab/main.dart' as rooklab;
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/pictures/scan_page.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/picture.dart';

import '../test/support/app.dart';
import '../test/support/printed_boards.dart';

/// Whether nobody else uses this device, so that the test may open windows on it and move the mouse. CI says so with
/// `--dart-define=ALONE=true`. On an emulator of Android, `tool/android_user.py` has to run then.
const _isAlone = bool.fromEnvironment('ALONE');

/// What is on the board of this picture, and of the one that Android shares.
const _drawn = 'r1bqkbnr/pppp1ppp/2n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R';
const _shared = '4kb1r/p2r1ppp/4qn2/1B2p1B1/4P3/1Q6/PPP2PPP/2KR4';

const _channel = PictureChannel();
final _unreadable = find.text('This is not a picture that RookLab can read.');

/// A page with a board on it, as a PNG file.
Future<Uint8List> _drawPage() async {
  final board = await drawPrintedBoard(_drawn);
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawColor(const Color(0xFFFFFFFF), BlendMode.src)
    ..drawImage(board, const Offset(120, 60), Paint());
  final page = await recorder.endRecording().toImage(900, 600);
  return (await page.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

Future<File> _savePage() async {
  final folder = Directory.systemTemp.createTempSync('rooklab-test');
  addTearDown(() => folder.deleteSync(recursive: true));
  // In a dialog of Windows, no other character than this one is allowed between folders.
  return File('${folder.path}${Platform.pathSeparator}page.png')
    ..writeAsBytesSync(await _drawPage());
}

extension on WidgetTester {
  Future<void> openRookLab() async {
    await rooklab.main();
    await pumpAndSettle();
  }

  /// Waits for something that another program does.
  Future<void> waitFor(Finder finder) async {
    final time = Stopwatch()..start();
    while (finder.evaluate().isEmpty) {
      if (time.elapsed > const Duration(seconds: 90)) {
        final texts = widgetList<Text>(find.byType(Text)).map((text) => text.data).nonNulls;
        fail('Nothing came: $finder. The page says: ${texts.join(' | ')}');
      }
      await pump(const Duration(milliseconds: 200));
    }
    await pumpAndSettle();
  }

  /// Waits until the page has read a board, and returns what is on it.
  Future<String> waitForBoard() async {
    await waitFor(find.byType(EditorBoard));
    return widget<EditorBoard>(find.byType(EditorBoard)).board.fen;
  }
}

final _isDesktop = Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// Runs another program until it ends, and fails with what that says if something is wrong.
Future<void> _run(String program, List<String> arguments) async {
  final answer = await Process.run(program, arguments);
  if (answer.exitCode != 0) fail('$program: ${answer.stdout}${answer.stderr}');
}

/// Has the program outside of the emulator do something. It reads the log of the device, where nothing arrives that a
/// test prints in its own zone.
void _ask(String what) => Zone.root.print('rooklab-test: $what');

/// What only the real system can show about pictures.
void testPictures() {
  testWidgets('finds a board and reads it', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final page = (await Picture.read(await _drawPage()))!;
    final time = Stopwatch()..start();
    final [board] = await container.read(findBoardsProvider)(page);
    debugPrint('The first picture took ${time.elapsedMilliseconds} ms');
    expect(board.board.fen, _drawn);
    time.reset();
    await container.read(findBoardsProvider)(page);
    debugPrint('The second picture took ${time.elapsedMilliseconds} ms');
  });

  testWidgets('copies a picture, and pastes it', (tester) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawColor(const Color(0xFF336699), BlendMode.src);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 5, 1), Paint()..color = const Color(0xFFFF8000));
    final image = await recorder.endRecording().toImage(30, 20);
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();

    expect(await _channel.copy(png), isTrue);
    final pasted = await Picture.read((await _channel.paste())!);
    expect((pasted!.width, pasted.height), (30, 20));
    expect(pasted.pixels.take(4), [0xFF, 0x80, 0, 0xFF]);
    expect(pasted.pixels.skip(pasted.pixels.length - 4), [0x33, 0x66, 0x99, 0xFF]);

    // Nothing was shared with the app.
    expect(await _channel.take(), isNull);
  });

  testWidgets('pastes a picture that another program has copied', (tester) async {
    final file = await _savePage();
    if (Platform.isWindows) {
      await _run('powershell', [
        '-NoProfile',
        '-STA',
        '-Command',
        'Add-Type -AssemblyName System.Windows.Forms, System.Drawing; '
            "[Windows.Forms.Clipboard]::SetImage([Drawing.Image]::FromFile('${file.path}'))",
      ]);
    } else if (Platform.isMacOS) {
      await _run('/usr/bin/osascript', [
        '-e',
        'set the clipboard to (read (POSIX file "${file.path}") as «class PNGf»)',
      ]);
    } else {
      // It goes on in the background until somebody else copies something.
      await Process.start('xclip', [
        ...['-selection', 'clipboard', '-t', 'image/png', '-i'],
        file.path,
      ], mode: ProcessStartMode.detached);
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    await tester.openRookLab();
    await tester.openAt(scanLocation);
    await tester.tap(find.text('Paste a picture'));
    expect(await tester.waitForBoard(), _drawn);
  }, skip: !(_isDesktop && _isAlone));

  testWidgets('opens the file that the user chooses', (tester) async {
    final file = await _savePage();
    await tester.openRookLab();
    await tester.openAt(scanLocation);
    // The user types the name when the window of the system is there.
    final user = Platform.isWindows
        ? _run('powershell', [
            '-NoProfile',
            '-Command',
            'Start-Sleep 5; Add-Type -AssemblyName System.Windows.Forms; '
                "[Windows.Forms.SendKeys]::SendWait('${file.path.replaceAll('~', '{~}')}{ENTER}')",
          ])
        : _run('bash', [
            '-c',
            // Typing letter by letter would complete the names of folders.
            r'printf %s "$0" | xclip -selection clipboard > /dev/null 2>&1; '
                'sleep 3; xdotool key ctrl+l; sleep 1; xdotool key ctrl+v; sleep 1; xdotool key Return',
            file.path,
          ]);
    await tester.tap(find.text('Choose a picture'));
    expect(await tester.waitForBoard(), _drawn);
    await user;
  }, skip: !((Platform.isWindows || Platform.isLinux) && _isAlone));

  testWidgets('scans the screens', (tester) async {
    expect(await _channel.captureScreens(), isNotEmpty);
  }, skip: !Platform.isWindows);

  testWidgets('scans another program behind this window', (tester) async {
    final file = await _savePage();
    final program = await Process.start('powershell', [
      '-NoProfile',
      '-Command',
      '''
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
\$picture = [Drawing.Image]::FromFile('${file.path}')
\$form = New-Object Windows.Forms.Form
\$form.FormBorderStyle = 'None'
\$form.StartPosition = 'Manual'
\$form.Location = New-Object Drawing.Point 20, 20
\$form.ClientSize = \$picture.Size
\$form.BackgroundImage = \$picture
\$form.TopMost = \$true
\$form.Add_Shown({ [Console]::WriteLine('ready') })
[Windows.Forms.Application]::Run(\$form)''',
    ]);
    // The file is in use until the program has ended, and RookLab gets the keyboard back then.
    Future<void> end() async {
      program.kill();
      await program.exitCode;
    }

    addTearDown(end);
    final problems = program.stderr.transform(systemEncoding.decoder).join();
    await tester.openRookLab();
    await program.stdout.first.timeout(
      const Duration(minutes: 1),
      onTimeout: () async {
        program.kill();
        fail('The other program did not open. ${await problems}');
      },
    );
    // The other program is in front of everything else, such as the console of CI, and RookLab is in front of that.
    _keepInFront(true);
    addTearDown(() => _keepInFront(false));
    await Future<void>.delayed(const Duration(seconds: 1));
    await _compareScreens();
    await tester.openAt(scanLocation);
    await tester.tap(find.text('Scan the screen'));
    expect(await tester.waitForBoard(), _drawn);
    await end();
    await tester.pump(const Duration(milliseconds: 500));
  }, skip: !(Platform.isWindows && _isAlone));

  testWidgets('opens a file that is dropped on the window', (tester) async {
    final file = await _savePage();
    await tester.openRookLab();
    if (Platform.isWindows) {
      _dropOnWindow(file.path);
    } else {
      await _run('python3', ['tool/drop_file.py', file.path]);
    }
    expect(await tester.waitForBoard(), _drawn);
  }, skip: !((Platform.isWindows || Platform.isLinux) && _isAlone));

  testWidgets('opens a file that macOS gives to it', (tester) async {
    final file = await _savePage();
    await tester.openRookLab();
    // RookLab.app/Contents/MacOS/RookLab
    final app = File(Platform.resolvedExecutable).parent.parent.parent.path;
    await _run('/usr/bin/open', ['-a', app, file.path]);
    expect(await tester.waitForBoard(), _drawn);
  }, skip: !(Platform.isMacOS && _isAlone));

  group('on Android', () {
    testWidgets('another app shares a picture', (tester) async {
      await tester.openRookLab();
      // None of these may end the app.
      for (final what in ['a picture that it may not read', 'no picture', 'a text instead']) {
        await tester.openAt('/settings');
        _ask('share $what');
        await tester.waitFor(_unreadable);
      }
      await tester.openAt('/settings');
      _ask('share a picture');
      expect(await tester.waitForBoard(), _shared);
    });

    testWidgets('the user chooses a picture', (tester) async {
      await tester.openRookLab();
      await tester.openAt(scanLocation);
      await tester.tap(find.text('Choose a picture'));
      _ask('choose the picture');
      expect(await tester.waitForBoard(), _shared);
    });

    testWidgets('the user takes a photo', (tester) async {
      await tester.openRookLab();
      await tester.openAt(scanLocation);
      await tester.tap(find.text('Take a photo'));
      _ask('take a photo');
      // There is no board in front of this camera.
      await tester.waitFor(find.textContaining('No board was found.'));
    });

    testWidgets('what was copied is still there after something was shared', (tester) async {
      await tester.openRookLab();
      final page = await _drawPage();
      expect(await _channel.copy(page), isTrue);
      await _channel.share(Uint8List.sublistView(page, 0, 100), name: 'position.png');
      // No frame is drawn as long as the list of apps is in front of this one.
      _ask('close the list of apps');
      await tester.waitFor(find.byType(Scaffold));
      // Android gives it to nobody but the app in front, and the list can come there at any moment.
      Uint8List? pasted;
      for (var i = 0; i < 100 && pasted == null; i++) {
        pasted = await _channel.paste();
        if (pasted == null) await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect(pasted, page);
    });
  }, skip: !(Platform.isAndroid && _isAlone));
}

final _kernel32 = DynamicLibrary.open('kernel32.dll');
final _user32 = DynamicLibrary.open('user32.dll');

/// Does what the Explorer does when somebody drops the file at [path] on the window.
void _dropOnWindow(String path) {
  final post = _user32
      .lookupFunction<
        Int32 Function(Pointer<Void>, Uint32, Pointer<Void>, IntPtr),
        int Function(Pointer<Void>, int, Pointer<Void>, int)
      >('PostMessageW');
  // What Windows calls DROPFILES: where the names begin, a place, and whether the names are in UTF-16. Two zeros end them.
  const header = 20;
  final files = _allocate(header + (path.length + 2) * 2, (content) {
    content.cast<Uint32>()[0] = header;
    content.cast<Uint32>()[4] = 1;
    (content + header).cast<Uint16>().asTypedList(path.length).setAll(0, path.codeUnits);
  });
  const wmDropFiles = 0x233;
  expect(post(_findWindow(), wmDropFiles, files, 0), isNot(0));
}

/// Keeps the window in front of all others, or no longer.
void _keepInFront(bool isInFront) {
  final setPosition = _user32
      .lookupFunction<
        Int32 Function(Pointer<Void>, IntPtr, Int32, Int32, Int32, Int32, Uint32),
        int Function(Pointer<Void>, int, int, int, int, int, int)
      >('SetWindowPos');
  const topMost = -1;
  const notTopMost = -2;
  // It stays where it is, as large as it is, and does not get the keyboard.
  const flags = 0x1 | 0x2 | 0x10;
  expect(setPosition(_findWindow(), isInFront ? topMost : notTopMost, 0, 0, 0, 0, flags), isNot(0));
}

/// Says what RookLab takes of the screen and what Windows itself does, and keeps both in build/screens. So it can be seen
/// whether RookLab looks wrongly, or the other program is not there.
Future<void> _compareScreens() async {
  final folder = Directory('build/screens')..createSync(recursive: true);
  final container = ProviderContainer();
  for (final (index, screen) in (await _channel.captureScreens()).indexed) {
    final png = (await (await imageOf(screen)).toByteData(format: ui.ImageByteFormat.png))!;
    File('${folder.path}/rooklab-$index.png').writeAsBytesSync(png.buffer.asUint8List());
    final boards = await container.read(findBoardsProvider)(screen);
    debugPrint(
      'RookLab takes screen $index: ${screen.width} x ${screen.height}, ${_sample(screen)}, '
      'boards: ${[for (final board in boards) board.board.fen]}',
    );
  }
  container.dispose();
  final answer = await Process.run('powershell', [
    ...['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'tool/windows_screen.ps1'],
    '${folder.absolute.path}/windows.png',
  ]);
  debugPrint('${answer.stdout}${answer.stderr}');
  final file = File('${folder.path}/windows.png');
  if (!file.existsSync()) return;
  final screen = (await Picture.read(file.readAsBytesSync(), longest: 100000))!;
  debugPrint('Windows takes: ${screen.width} x ${screen.height}, ${_sample(screen)}');
}

/// A few colours of a screen. The other program is white at its edges, from 20, 20 to 920, 620.
String _sample(Picture screen) => [
  for (final (x, y) in const [(5, 5), (40, 40), (900, 40), (40, 600), (900, 600), (1000, 700)])
    if (x < screen.width && y < screen.height) '$x,$y: ${_colour(screen, x, y)}',
].join('  ');

String _colour(Picture picture, int x, int y) => [
  for (final part in picture.pixels.skip((y * picture.width + x) * 4).take(3))
    part.toRadixString(16).padLeft(2, '0'),
].join();

/// The window of RookLab.
Pointer<Void> _findWindow() {
  final find = _user32
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>, Pointer<Void>),
        Pointer<Void> Function(Pointer<Void>, Pointer<Void>)
      >('FindWindowW');
  const kind = 'FLUTTER_RUNNER_WIN32_WINDOW';
  // This memory does not move, so its address is what Windows calls a handle of it.
  final name = _allocate(
    (kind.length + 1) * 2,
    (content) => content.cast<Uint16>().asTypedList(kind.length).setAll(0, kind.codeUnits),
    canMove: false,
  );
  final window = find(name, nullptr);
  expect(window, isNot(nullptr));
  return window;
}

/// Memory full of zeros that Windows can take over, after [fill] has written into it.
Pointer<Void> _allocate(int size, void Function(Pointer<Uint8>) fill, {bool canMove = true}) {
  final allocate = _kernel32
      .lookupFunction<Pointer<Void> Function(Uint32, IntPtr), Pointer<Void> Function(int, int)>(
        'GlobalAlloc',
      );
  final lock = _kernel32
      .lookupFunction<
        Pointer<Uint8> Function(Pointer<Void>),
        Pointer<Uint8> Function(Pointer<Void>)
      >('GlobalLock');
  final unlock = _kernel32
      .lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('GlobalUnlock');
  final memory = allocate(canMove ? 0x42 : 0x40, size);
  fill(lock(memory));
  unlock(memory);
  return memory;
}
