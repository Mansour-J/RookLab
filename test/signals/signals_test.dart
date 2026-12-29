import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/signals/sound_player.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart';

/// The vibrations since the last time that somebody asked.
class _Vibrations {
  _Vibrations(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        _given.add((call.arguments as String).replaceFirst('HapticFeedbackType.', ''));
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  }

  final _given = <String>[];

  List<String> take() {
    final given = [..._given];
    _given.clear();
    return given;
  }
}

void main() {
  testWidgets('a move, a capture and a check sound and feel different', (tester) async {
    await tester.startApp();
    final vibrations = _Vibrations(tester);
    await tester.tapMoves(['e2e4']);
    expect(sounds.takePlayed(), ['wood/move']);
    // Picking up the piece is felt too.
    expect(vibrations.take(), ['selectionClick', 'lightImpact']);

    await tester.show(readGame('1. e4 d5').game.toEnd());
    sounds.takePlayed();
    vibrations.take();
    await tester.tapMoves(['e4d5']);
    expect(sounds.takePlayed(), ['wood/capture']);
    expect(vibrations.take(), ['selectionClick', 'mediumImpact']);

    await tester.show(readGame('1. e4 f5').game.toEnd());
    sounds.takePlayed();
    vibrations.take();
    await tester.tapMoves(['d1h5']);
    expect(sounds.takePlayed(), ['wood/move', 'wood/check']);
    expect(vibrations.take(), ['selectionClick', 'heavyImpact']);
  });

  testWidgets('castling and taking en passant are heard as what they are', (tester) async {
    await tester.startApp();
    await tester.show(readGame('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5').game.toEnd());
    sounds.takePlayed();
    await tester.tapMoves(['e1g1']);
    expect(sounds.takePlayed(), ['wood/move']);

    await tester.show(readGame('1. e4 a6 2. e5 d5').game.toEnd());
    sounds.takePlayed();
    await tester.tapMoves(['e5d6']);
    expect(sounds.takePlayed(), ['wood/capture']);
  });

  testWidgets('going back and opening another game are only felt', (tester) async {
    await tester.startApp(screen: Screens.phone);
    await tester.tapMoves(['e2e4', 'e7e5']);
    final vibrations = _Vibrations(tester);
    sounds.takePlayed();
    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    expect(vibrations.take(), ['selectionClick']);
    expect(sounds.takePlayed(), isEmpty);
    await tester.pressKey(LogicalKeyboardKey.arrowRight);
    expect(sounds.takePlayed(), ['wood/move']);
    await tester.show(readGame('1. d4 d5 2. c4').game.toEnd());
    expect(sounds.takePlayed(), isEmpty);
  });

  testWidgets('a game against the computer has a start and an end', (tester) async {
    await tester.startApp();
    await tester.openScreen('Play');
    final play = tester.container().read(playProvider.notifier);
    void start(Side side) => play.start(
      GameSetup(opponent: const MaiaOpponent(1500), side: side, timeControl: null),
      userName: 'You',
    );
    start(Side.white);
    await tester.pumpAndSettle();
    expect(sounds.takePlayed(), ['wood/genericNotify']);
    play.resign();
    await tester.pumpAndSettle();
    expect(sounds.takePlayed(), ['wood/defeat']);
    play.close();
    await tester.pumpAndSettle();
  });

  testWidgets('warns once when the time of the user is running out', (tester) async {
    await tester.startApp();
    await tester.openScreen('Play');
    final container = tester.container();
    final play = container.read(playProvider.notifier);
    // The engine of the tests does not answer by itself.
    await container.read(playFeedbackProvider.notifier).select(false);
    await container.read(pauseAtBlundersProvider.notifier).select(false);
    final control = container
        .read(timeControlProvider.notifier)
        .choices
        .values
        .nonNulls
        .reduce((a, b) => a.minutes <= b.minutes ? a : b);
    play.start(
      GameSetup(opponent: const MaiaOpponent(1500), side: Side.white, timeControl: control),
      userName: 'You',
    );
    await tester.pumpAndSettle();
    // The clock starts with the first move.
    await tester.tapMoves(['e2e4']);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    sounds.takePlayed();
    await tester.pump(Duration(minutes: control.minutes) - const Duration(seconds: 25));
    expect(sounds.takePlayed(), isEmpty);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(sounds.takePlayed(), ['wood/lowTime']);
    play.close();
    await tester.pumpAndSettle();
  });

  testWidgets('sounds can be changed and turned off', (tester) async {
    await tester.startApp(screen: Screens.tablet);
    await tester.openScreen('Settings');
    await tester.scrollUntilVisible(
      find.text('Vibrate'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    sounds.takePlayed();

    await tester.ensureVisible(find.text('Piano'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Piano'));
    expect(sounds.takePlayed(), ['piano/move']);
    expect(sounds.prepared, contains('piano/victory'));

    await tester.ensureVisible(find.text('Play sounds'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Play sounds'));
    expect(find.text('Piano'), findsNothing);
    await tester.openBoard();
    await tester.tapMoves(['e2e4']);
    expect(sounds.takePlayed(), isEmpty);

    await tester.startApp();
    await tester.tapMoves(['e7e5']);
    expect(sounds.takePlayed(), isEmpty);
    expect(sounds.prepared, isEmpty);
  });

  test('sounds are loaded as soon as they are turned on, so that the first is not late', () async {
    storePreferences({'signals.sound': 'off', 'signals.soundSet': 'piano'});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    final player = FakeSoundPlayer();
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        soundPlayerProvider.overrideWithValue(player),
      ],
    );
    addTearDown(container.dispose);
    container.listen(signalsProvider, (_, _) {});
    expect(player.prepared, isEmpty);
    await container.read(soundIsOnProvider.notifier).select(true);
    await container.pump();
    expect(player.prepared, {for (final sound in Sound.values) 'piano/${sound.name}'});
  });

  testWidgets('choices are felt, unless vibration is off', (tester) async {
    await tester.startApp();
    final vibrations = _Vibrations(tester);
    await tester.openScreen('Settings');
    expect(vibrations.take(), ['selectionClick']);
    await tester.tapAndSettle(find.text('Light'));
    expect(vibrations.take(), ['selectionClick']);

    await tester.container().read(vibrationIsOnProvider.notifier).select(false);
    await tester.openBoard();
    await tester.tapMoves(['e2e4']);
    expect(vibrations.take(), isEmpty);
    expect(sounds.takePlayed(), contains('wood/move'));
  });

  testWidgets('a computer does not vibrate, and does not offer it', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    final vibrations = _Vibrations(tester);
    await tester.tapMoves(['e2e4']);
    expect(vibrations.take(), isEmpty);
    await tester.openScreen('Settings');
    await tester.scrollUntilVisible(
      find.text('Play sounds'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Vibrate'), findsNothing);
    expect(find.byType(SwitchListTile), findsWidgets);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
