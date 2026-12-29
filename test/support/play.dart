import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/storage/setting.dart';

import 'app.dart';
import 'chess.dart';

extension PlayTester on WidgetTester {
  PlayController get play => container().read(playProvider.notifier);
  PlayState get game => container().read(playProvider)!;

  /// The moves of the game, also if an earlier position is on the board.
  String get moves => game.line.line;

  Future<void> choose<T>(SettingProvider<T> setting, T choice) async {
    await container().read(setting.notifier).select(choice);
    await pumpAndSettle();
  }

  /// Starts the app with a game against [opponent], without going through the choices. Maia will play the
  /// [answers].
  Future<void> startPlaying({
    Opponent opponent = const MaiaOpponent(1500),
    Side side = Side.white,
    TimeControl? timeControl,
    bool hasFeedback = false,
    Size screen = Screens.phone,
    Position from = Chess.initial,
    List<String> answers = const [],
    Map<SettingProvider<bool>, bool> switches = const {},
    DownloadStore? downloads,
  }) async {
    await startApp(screen: screen, downloads: downloads);
    maia.moves.addAll(answers);
    await choose(playFeedbackProvider, hasFeedback);
    for (final MapEntry(key: setting, value: isOn) in switches.entries) {
      await choose(setting, isOn);
    }
    await openScreen('Play');
    play.start(
      GameSetup(opponent: opponent, side: side, timeControl: timeControl),
      userName: 'You',
      from: from,
    );
    await pumpAndSettle();
  }

  /// Puts the game away, because a test may not leave its clock or a thoughtful opponent behind.
  Future<void> stopPlaying() async {
    play.close();
    await pump(const Duration(seconds: 1));
    await pumpAndSettle();
  }

  /// Gives the opponent the time that it always takes.
  Future<void> letOpponentMove() async {
    await pump(const Duration(milliseconds: 700));
    await pumpAndSettle();
  }

  /// Lets time pass until [moves] are all that was played, and no longer.
  Future<void> waitFor(String moves) async {
    for (var i = 0; i < 40 && this.moves != moves; i++) {
      await pump(const Duration(milliseconds: 50));
    }
    expect(this.moves, moves);
    // For what is on the screen.
    await pump();
  }

  /// Plays each of [moves], and lets the opponent answer.
  Future<void> playAndWait(List<String> moves) async {
    for (final uci in moves) {
      await tapMoves([uci]);
      await letOpponentMove();
    }
  }
}
