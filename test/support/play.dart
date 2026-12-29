import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/storage/setting.dart';

import 'app.dart';
import 'chess.dart';

/// The queen can take the pawn on f7, but then it is lost. The coach stops the game at that.
final beforeBlunder = positionFrom(
  'r1bqkbnr/pppp1ppp/2n5/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR w KQkq - 2 3',
);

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
  /// [answers]. The game does not wait for the engine of the tests, which says nothing by itself, unless the
  /// [switches] turn something on that needs it.
  Future<void> startPlaying({
    Opponent opponent = const MaiaOpponent(1500),
    Side side = Side.white,
    TimeControl? timeControl,
    bool hasFeedback = false,
    bool hasHelp = true,
    Size screen = Screens.phone,
    Position from = Chess.initial,
    List<String> answers = const [],
    Map<SettingProvider<bool>, bool> switches = const {},
    DownloadStore? downloads,
  }) async {
    await startApp(screen: screen, downloads: downloads);
    maia.moves.addAll(answers);
    await choose(playFeedbackProvider, hasFeedback);
    await choose(pauseAtBlundersProvider, false);
    for (final MapEntry(key: setting, value: isOn) in switches.entries) {
      await choose(setting, isOn);
    }
    await openScreen('Play');
    play.start(
      GameSetup(opponent: opponent, side: side, timeControl: timeControl, hasHelp: hasHelp),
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

  /// Lets the engine say how good the position that it looks at is for the side to move, and what is [best].
  Future<void> judge(String score, {String best = 'a2a3'}) async {
    expect(engine.isSearching, isTrue);
    engine
      ..report(14, ['$score pv $best'])
      ..finish(best);
    await pumpAndSettle();
  }

  /// How often the engine was asked something.
  int get questions => engine.commands.where((command) => command.startsWith('go')).length;

  /// Plays each of [moves], and lets the opponent answer.
  Future<void> playAndWait(List<String> moves) async {
    for (final uci in moves) {
      await tapMoves([uci]);
      await letOpponentMove();
    }
  }
}
