import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/app/load_app.dart';
import 'package:rooklab/app/past_run.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/bots/classics.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/folding_line.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/notation/move_list.dart';
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/pictures/picture_sources.dart';
import 'package:rooklab/signals/sound_player.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/puzzle_file.dart';
import 'package:rooklab/storage/saved_text.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:sqlite3/sqlite3.dart';

import 'downloads.dart';
import 'engine.dart';
import 'pictures.dart';
import 'post_hog.dart';
import 'web.dart';

/// Window sizes, in logical pixels, that stand for the devices RookLab is designed for.
abstract final class Screens {
  static const smallPhone = Size(360, 640);
  static const phone = Size(412, 915);
  static const phoneSideways = Size(915, 412);
  static const tablet = Size(820, 1180);
  static const tabletSideways = Size(1180, 820);
  static const desktop = Size(1440, 900);

  static const all = {
    'small phone': smallPhone,
    'phone': phone,
    'phone held sideways': phoneSideways,
    'tablet': tablet,
    'tablet held sideways': tabletSideways,
    'desktop': desktop,
  };
}

/// Replaces the platform's preferences store by one in memory that holds [values].
void storePreferences(Map<String, Object> values) =>
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData(values);

/// The files of the app by their names. They are still there when it is started again.
final savedTexts = <String, String>{};

Future<SavedText> _openText(String name) async =>
    SavedText(initial: savedTexts[name], write: (text) async => savedTexts[name] = text);

/// The database of the app. It stays the same when the app is started again.
late Database database;
var _hasDatabase = false;

void _makeDatabase() {
  if (_hasDatabase) return;
  database = prepareDatabase(sqlite3.openInMemory());
  _hasDatabase = true;
  addTearDown(() {
    database.close();
    _hasDatabase = false;
  });
}

/// The engine that the app started last.
late FakeEngine engine;

/// The Maia of the app. A new one for each test.
late FakeMaia maia;

/// The old programs of the app. New ones for each test.
late FakeClassics classics;

/// The internet of the app. A new one for each test.
late FakeWeb web;

/// The loudspeaker of the app. A new one for each test.
late FakeSoundPlayer sounds;

/// The clipboard for pictures, the screens, and the other apps that share pictures. A new one for each test.
late FakePictures pictures;

class FakeSoundPlayer implements SoundPlayer {
  /// What was played since the last time that somebody asked, such as `sfx/move`.
  List<String> takePlayed() {
    final played = [..._played];
    _played.clear();
    return played;
  }

  final _played = <String>[];
  final prepared = <String>{};

  static String _nameOf(String asset) =>
      asset.replaceFirst('assets/sounds/', '').replaceFirst('.mp3', '');

  @override
  void prepare(Iterable<String> assets) => prepared.addAll(assets.map(_nameOf));

  @override
  void play(String asset) => _played.add(_nameOf(asset));
}

extension AppTester on WidgetTester {
  /// What the system says when the user turns to something else, or comes back.
  Future<void> changeLifecycle(List<AppLifecycleState> states) async {
    states.forEach(binding.handleAppLifecycleStateChanged);
    await pump();
  }

  /// Starts the app like `main`. Starting it a second time is like closing and opening it.
  ///
  /// With [downloads], the engine and Maia are no part of the app. Most tests are about the board, so
  /// this opens it, unless [onBoard] is false. Then the app is on its first page.
  ///
  /// It only looks for a new version by itself if there is an [internet] for that, and only counts what
  /// is used if there is a [postHog] to send it to.
  Future<void> startApp({
    Size screen = Screens.phone,
    Future<Database> Function()? openGames,
    DownloadStore? downloads,
    UpdateInstaller? updateInstaller,
    EngineDevice? device,
    List<Override> overrides = const [],
    bool onBoard = true,
    FakeWeb? internet,
    FakePostHog? postHog,
    ErrorLog? errors,
    List<ErrorReport> crashes = const [],
    FakePictures? withPictures,
    bool settles = true,
  }) async {
    if (SharedPreferencesAsyncPlatform.instance == null) storePreferences({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    addTearDown(savedTexts.clear);
    maia = FakeMaia();
    classics = FakeClassics();
    web = internet ?? FakeWeb();
    sounds = FakeSoundPlayer();
    pictures = withPictures ?? FakePictures();
    _makeDatabase();
    // An app that is still open is closed first.
    final open = find.byType(RookLabApp).evaluate().isEmpty ? null : container();
    await pumpWidget(const SizedBox());
    open?.dispose();
    resizeTo(screen);
    addTearDown(view.reset);

    // Loading images takes real time, which stands still in a test.
    final app = await runAsync(
      () => loadApp(
        errors: errors,
        openText: _openText,
        openGames: openGames ?? () async => database,
        openDownloads: () async => downloads ?? FakeDownloads(),
        // Most tests are about something else.
        builtIn: downloads == null ? Download.of(DownloadGroup.players).toSet() : const {},
        connectToEngine: () async => engine = FakeEngine(listsOptions: !testDevice.isPhone),
        getMaia: () async => maia.choose,
        getText: web.getText,
        getBytes: web.getBytes,
        sendForm: web.sendForm,
        sendJson: (postHog ?? FakePostHog()).sendJson,
        soundPlayer: sounds,
        findFacts: (jobs, openings) async => findFacts(jobs, openings),
        updateInstaller: updateInstaller ?? const NoInstaller(),
        overrides: [
          if (internet == null) looksForUpdatesProvider.overrideWithValue(false),
          pastRunProvider.overrideWithValue(
            (since) async => (
              device: (processor: 'arm64', systemVersion: '14'),
              crashes: [
                for (final crash in crashes)
                  if (crash.time.isAfter(since)) crash,
              ],
            ),
          ),
          engineDeviceProvider.overrideWithValue(device ?? testDevice),
          if (postHog != null) statisticsTargetProvider.overrideWithValue(FakePostHog.target),
          classicsProvider.overrideWithValue(classics.choose),
          pictureChannelProvider.overrideWithValue(pictures),
          lostPhotoProvider.overrideWithValue(() async => pictures.lostPhoto),
          puzzleReaderProvider.overrideWithValue((query) async => choosePuzzles(query)),
          puzzleCounterProvider.overrideWithValue((query) async => countPuzzles(query)),
          splitBookProvider.overrideWithValue((bytes) async => splitBook(bytes)),
          ...overrides,
        ],
      ),
    );
    await pumpWidget(app!);
    addTearDown(container().dispose);
    // A picture takes real time.
    if (settles) await pumpAndSettle();
    if (onBoard) await openBoard();
  }

  /// Opens the board as it was left. It is not in the navigation.
  Future<void> openBoard() => openAt(boardLocation);

  Future<void> openAt(String location) async {
    container().read(routerProvider).go(location);
    await pumpAndSettle();
  }

  void resizeTo(Size screen) => view
    ..devicePixelRatio = 2
    ..physicalSize = screen * 2;

  /// Presses [key] while the [modifiers] are held down.
  Future<void> pressKey(
    LogicalKeyboardKey key, [
    List<LogicalKeyboardKey> modifiers = const [],
  ]) async {
    for (final modifier in modifiers) {
      await sendKeyDownEvent(modifier);
    }
    await sendKeyEvent(key);
    for (final modifier in modifiers.reversed) {
      await sendKeyUpEvent(modifier);
    }
    await pumpAndSettle();
  }

  /// Types [text] in the field that has the focus, and presses Enter.
  Future<void> typeMove(String text) async {
    testTextInput.enterText(text);
    await testTextInput.receiveAction(TextInputAction.done);
    await pumpAndSettle();
  }

  /// Opens the screen that the navigation calls [destination]. A page without the navigation is left first.
  Future<void> openScreen(String destination) async {
    for (var i = 0; i < 5 && _navigation.evaluate().isEmpty; i++) {
      await binding.handlePopRoute();
      await pumpAndSettle();
    }
    // The bar of a low phone has no names in sight.
    final inBar = find.byWidgetPredicate(
      (widget) => widget is NavigationDestination && widget.label == destination,
    );
    await tapAndSettle(
      inBar.evaluate().isNotEmpty
          ? inBar
          : find.descendant(of: find.byType(NavigationRail), matching: find.text(destination)),
    );
  }

  static final _navigation = find.byWidgetPredicate(
    (widget) => widget is NavigationRail || widget is NavigationBar,
  );

  /// Opens the list of licences from the last page of the settings.
  Future<void> openLicences() => _openFromAbout('Open-source licences');

  /// Opens the dialog to send feedback from the last page of the settings.
  Future<void> openFeedback() => _openFromAbout('Send feedback');

  Future<void> _openFromAbout(String label) async {
    await openAt('/settings/about');
    final entry = find.text(label);
    await scrollUntilVisible(entry, 200, scrollable: find.byType(Scrollable).last);
    await pumpAndSettle();
    await tapAndSettle(entry);
  }

  Future<void> tapAndSettle(FinderBase<Element> finder) async {
    await tap(finder);
    await pumpAndSettle();
  }

  /// Taps a line that shows more below it, or no longer does.
  Future<void> tapLine(String label) async {
    final line = find.widgetWithText(FoldingLine, label);
    if (line.evaluate().isEmpty) {
      // A field for text can be scrolled too, so the last of all may not be the page.
      final page = find.descendant(
        of: find.byType(ListView).last,
        matching: find.byType(Scrollable),
      );
      await scrollUntilVisible(line, 150, scrollable: page.first);
    }
    // The line also has what is below it.
    final text = find.descendant(of: line, matching: find.text(label)).first;
    await ensureVisible(text);
    await pumpAndSettle();
    await tapAndSettle(text);
  }
}

/// The button that starts a game. What it says depends on who plays.
final startGameButton = find.widgetWithIcon(FilledButton, Icons.play_arrow);

/// The clipboard of the platform, for a test to look at and to break.
class FakeClipboard {
  FakeClipboard(TestDefaultBinaryMessenger messenger) {
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (!call.method.startsWith('Clipboard.')) return null;
      if (isInUse) throw PlatformException(code: 'Clipboard error');
      switch (call.method) {
        case 'Clipboard.getData':
          timesRead++;
          return text == null ? null : {'text': text};
        case 'Clipboard.hasStrings':
          return {'value': text != null};
        case 'Clipboard.setData':
          text = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  }

  String? text;

  /// Whether another program keeps it to itself.
  bool isInUse = false;

  int timesRead = 0;
}

/// The platforms with a mouse and a keyboard.
final desktops = TargetPlatformVariant.desktop();

/// One of the [desktops], where they are all the same.
final windows = TargetPlatformVariant.only(TargetPlatform.windows);

extension BoardTester on WidgetTester {
  /// With room for it, some of what is in the menu is a button too, and is not in the menu then.
  Future<void> chooseFromMenu(String label) async {
    final button = find.widgetWithText(TextButton, label).hitTestable();
    if (button.evaluate().isNotEmpty) return tapAndSettle(button);
    await tapAndSettle(find.byTooltip('More'));
    final item = find.widgetWithText(MenuItemButton, label);
    // In a small window the menu scrolls.
    await ensureVisible(item);
    await pumpAndSettle();
    await tapAndSettle(item);
  }

  /// Puts [game] on the board, as if it had been played there.
  Future<void> show(Game game) async {
    container().read(boardControllerProvider.notifier).load(game);
    await pumpAndSettle();
  }

  /// The move that is marked in the move list, if that is in sight.
  String? get currentMove {
    final marked = find.descendant(
      of: find.byType(MoveList),
      matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.selected == true),
    );
    if (marked.evaluate().isEmpty) return null;
    final list = getRect(find.byType(MoveList));
    final button = getRect(marked);
    if (button.top < list.top || button.bottom > list.bottom) return null;
    return widget<Text>(find.descendant(of: marked, matching: find.byType(Text))).textSpan!
        .toPlainText();
  }

  Chessboard get _board => widget(find.byType(Chessboard));

  Side get orientation => _board.orientation;

  /// The pieces as drawn, in the notation of the first field of a FEN.
  String get piecesOnBoard {
    final painters = widgetList<CustomPaint>(find.byType(CustomPaint)).map((p) => p.painter);
    return writeFen(painters.whereType<PiecesPainter>().single.pieces);
  }

  Offset centerOf(Square square) {
    final area = getRect(find.byType(Chessboard));
    final (column, row) = orientation == Side.white
        ? (square.file, 7 - square.rank)
        : (7 - square.file, square.rank);
    return area.topLeft + Offset(column + 0.5, row + 0.5) * (area.width / 8);
  }

  /// Taps the piece and then the square it should go to, for each move.
  Future<void> tapMoves(List<String> uciMoves) async {
    for (final uci in uciMoves) {
      final move = NormalMove.fromUci(uci);
      await tapAt(centerOf(move.from));
      await pump();
      await tapAt(centerOf(move.to));
      await pumpAndSettle();
    }
  }

  Future<void> dragMove(String uci) async {
    final move = NormalMove.fromUci(uci);
    final pointer = await startGesture(centerOf(move.from));
    await pump();
    await pointer.moveTo(centerOf(move.to));
    await pump();
    await pointer.up();
    await pumpAndSettle();
  }
}
