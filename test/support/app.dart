import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/app/app.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/move_list.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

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

extension AppTester on WidgetTester {
  /// Starts the app as `main` does. Starting it a second time is like closing and opening it.
  Future<void> startApp({Size screen = Screens.phone}) async {
    if (SharedPreferencesAsyncPlatform.instance == null) storePreferences({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    resizeTo(screen);
    addTearDown(view.reset);

    final preferences = await openPreferences();
    await pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [preferencesProvider.overrideWithValue(preferences)],
        child: const RookLabApp(),
      ),
    );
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

  Future<void> tapAndSettle(FinderBase<Element> finder) async {
    await tap(finder);
    await pumpAndSettle();
  }
}

/// The platforms with a mouse and a keyboard.
final desktops = TargetPlatformVariant.desktop();

extension BoardTester on WidgetTester {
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
    return widget<Text>(find.descendant(of: marked, matching: find.byType(Text))).data;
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
