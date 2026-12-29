import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

  /// Starts the app with a game against [opponent], without going through the choices.
  Future<void> startPlaying({
    Opponent opponent = const MaiaOpponent(1500),
    Side side = Side.white,
    TimeControl? timeControl,
    bool hasFeedback = false,
    Size screen = Screens.phone,
    Position from = Chess.initial,
  }) async {
    await startApp(screen: screen);
    await choose(playFeedbackProvider, hasFeedback);
    await openScreen('Play');
    play.start(
      GameSetup(opponent: opponent, side: side, timeControl: timeControl),
      userName: 'You',
      from: from,
    );
    await pumpAndSettle();
  }

  /// Puts the game away, because a test may not leave its clock behind.
  Future<void> stopPlaying() async {
    play.close();
    await pumpAndSettle();
  }

  /// Gives the opponent the time that it always takes.
  Future<void> letOpponentMove() async {
    await pump(const Duration(milliseconds: 700));
    await pumpAndSettle();
  }

  /// Plays each of [moves], and lets the opponent answer.
  Future<void> playAndWait(List<String> moves) async {
    for (final uci in moves) {
      await tapMoves([uci]);
      await letOpponentMove();
    }
  }
}
