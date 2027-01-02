import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/bots_setup.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/features/play/play_clock.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/move_field.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/engine.dart';
import '../support/games.dart';

const _comet = CharacterOpponent(Character.comet, 1100);
const _maia = MaiaOpponent(1500);

/// A Maia that thinks until a test lets it answer.
class _SlowMaia extends FakeMaia {
  final _answers = <Completer<Move>>[];

  /// How many moves it was asked for.
  int get asked => _answers.length;

  void answer(String uci) => _answers.last.complete(move(uci));

  @override
  Future<Move> choose(
    List<Position> positions, {
    required int rating,
    ChooseFromChances choose = chooseLikePeople,
  }) {
    _answers.add(Completer());
    return _answers.last.future;
  }
}

/// [count] moves of two kings and their pawns. Nobody could claim a draw in it: a pawn moves often enough, and
/// the kings go where they have been least.
Game _longGame(int count) {
  var game = gameFrom('k7/ppp5/8/8/8/8/5PPP/7K w - - 0 1');
  final visits = <String, int>{};
  int visitsAfter(Move move) => visits[_placeOf(game.position.play(move))] ?? 0;
  while (game.moves.length < count) {
    final position = game.position;
    final isPawnsTurn = position.halfmoves > 80;
    final moves = [
      for (final MapEntry(key: from, value: targets) in position.legalMoves.entries)
        for (final to in targets.squares)
          // The kings stay on their side, so that nobody loses anything.
          if (position.board.pawns.has(from)
              ? isPawnsTurn
              : !isPawnsTurn && (position.turn == Side.white ? to.rank <= 2 : to.rank >= 5))
            NormalMove(from: from, to: to),
    ];
    game = game.play(moves.reduce((a, b) => visitsAfter(b) < visitsAfter(a) ? b : a));
    visits.update(_placeOf(game.position), (count) => count + 1, ifAbsent: () => 1);
  }
  return game;
}

/// Where the pieces are, and who has to move.
String _placeOf(Position position) => position.fen.split(' ').take(2).join(' ');

extension on WidgetTester {
  PlayController get play => container().read(playProvider.notifier);
  PlayState get game => container().read(playProvider)!;
  String get moves => game.line.line;

  Finder get playButton => startGameButton;

  Future<void> openBots({Size screen = Screens.tablet, FakeDownloads? downloads}) async {
    await startApp(screen: screen, downloads: downloads);
    await openScreen('Play');
    await tapAndSettle(find.text('Two bots'));
  }

  /// Lets two bots play, without going through all the choices.
  Future<void> startBots({
    Opponent white = _comet,
    Opponent black = _maia,
    Position from = Chess.initial,
    MatchSpeed speed = MatchSpeed.normal,
    FakeMaia? otherMaia,
    List<String> moves = const [],
    bool hasBar = false,
  }) async {
    await openBots();
    if (otherMaia != null) maia = otherMaia;
    maia.moves.addAll(moves);
    await container().read(matchSpeedProvider.notifier).select(speed);
    await container().read(matchBarProvider.notifier).select(hasBar);
    play.start(
      GameSetup.between(white: white, black: black, timeControl: null),
      userName: 'You',
      from: from,
    );
    await pump();
    await pump();
  }

  /// Gives a bot the time that a move takes.
  Future<void> watchOneMove([MatchSpeed speed = MatchSpeed.normal]) async {
    await pump(speed.shortestMove);
    await pump();
    await pump();
  }

  Score? get barScore => widget<EvaluationBar>(find.byType(EvaluationBar)).score;

  /// The engine says how good the position that it looks at is for the side to move, and how it would go on.
  Future<void> say(String score, String moves) async {
    engine
      ..report(14, ['$score pv $moves'])
      ..finish(moves.split(' ').first);
    await pump();
    await pump();
  }

  /// How often the engine was asked, and with which skill.
  int get questions => engine.commands.where((command) => command.startsWith('go')).length;
  List<String> get skills => [
    for (final command in engine.commands)
      if (command.startsWith('setoption name Skill Level')) command.split(' ').last,
  ];

  /// Ends the thinking, because a test may not leave a timer behind.
  Future<void> endGame() async {
    play.close();
    await pump(const Duration(minutes: 1));
    await pumpAndSettle();
  }

  /// What a screen reader says about how the game stands.
  String get spoken => getSemantics(find.byType(ExerciseMessage)).label;
}

void main() {
  group('before the match', () {
    testWidgets('two bots are chosen, and the opponent of the user stays', (tester) async {
      await tester.openBots();
      expect(find.byType(BotsSetup), findsOneWidget);
      final before = tester.container().read(chosenOpponentProvider).name;
      // The first bar is for White.
      await tester.tapAndSettle(find.text('Stockfish').first);
      await tester.tapAndSettle(find.text('Bots').last);
      await tester.ensureVisible(find.text('Sargon'));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Sargon'));
      await tester.tapAndSettle(
        find.widgetWithText(FilledButton, 'Watch Stockfish level 1 against Sargon level 1'),
      );
      expect(find.text('Stockfish level 1'), findsOneWidget);
      expect(find.text('Sargon level 1'), findsOneWidget);
      expect(find.text('Stockfish level 1 is thinking'), findsOneWidget);
      expect(tester.game.game.tags['White'], 'Stockfish level 1');
      expect(tester.game.game.tags['Black'], 'Sargon level 1');
      expect(tester.container().read(chosenOpponentProvider).name, before);
      engine.finish();
      await tester.watchOneMove();
      await tester.watchOneMove();
      expect(classics.asked, [(Classic.sargon, 1, 1)]);
      await tester.endGame();

      // They are still chosen the next time.
      await tester.startApp();
      await tester.openScreen('Play');
      expect(tester.container().read(pairingProvider), Pairing.bots);
      final names = [
        for (final side in Side.values) tester.container().read(botChoices[side]!.opponent).name,
      ];
      expect(names, ['Stockfish level 1', 'Sargon level 1']);
    });

    testWidgets('only two Stockfishes can play Chess960', (tester) async {
      await tester.openBots(screen: Screens.tablet);
      expect(find.text('Chess960'), findsNothing);
      await tester.tapAndSettle(find.text('Stockfish').first);
      expect(find.text('Chess960'), findsNothing);
      await tester.tapAndSettle(find.text('Stockfish').last);
      await tester.ensureVisible(find.text('Chess960'));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Chess960'));
      // One of them changes its mind, and the ordinary start is the only one again.
      await tester.ensureVisible(find.text('Maia').last);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Maia').last);
      await tester.tapAndSettle(tester.playButton);
      expect(tester.game.line.start.position, Chess.initial);
      await tester.endGame();
    });

    testWidgets('what both need is downloaded at once', (tester) async {
      final downloads = FakeDownloads();
      await tester.openBots(downloads: downloads);
      await tester.tapAndSettle(find.text('Stockfish').first);
      await tester.tapAndSettle(tester.playButton);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tapAndSettle(find.text('Not now'));
      expect(tester.container().read(playProvider), isNull);
      await tester.tapAndSettle(tester.playButton);
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Download'));
      expect(downloads.running, {Download.stockfish, Download.maia});
      downloads
        ..finish(Download.stockfish)
        ..finish(Download.maia);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Stockfish level 1 is thinking'), findsOneWidget);
      await tester.endGame();
    });

    testWidgets('they do not play with too many pieces', (tester) async {
      await tester.openBots();
      tester
          .container()
          .read(playStartProvider.notifier)
          .select(positionFrom('4k3/8/8/8/8/P7/PPPPPPPP/4K3 w - - 0 1'), Side.white);
      await tester.pumpAndSettle();
      expect(find.textContaining('The computer cannot play that.'), findsOneWidget);
      expect(tester.widget<FilledButton>(tester.playButton).onPressed, isNull);
    });

    testWidgets('they can go on from a position', (tester) async {
      await tester.openBots();
      tester
          .container()
          .read(playStartProvider.notifier)
          .select(positionFrom('6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1'), Side.white);
      await tester.pumpAndSettle();
      expect(find.text('White to move'), findsOneWidget);
      maia.moves.add('d1d8');
      await tester.tapAndSettle(tester.playButton);
      await tester.watchOneMove();
      await tester.pumpAndSettle();
      expect(find.text('White wins'), findsOneWidget);
    });
  });

  group('the match', () {
    testWidgets('goes on by itself until mate, and is kept without a side', (tester) async {
      await tester.startBots(moves: ['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      expect(find.text('Comet 1100 is thinking'), findsOneWidget);
      expect(find.byType(PlayClock), findsNothing);
      expect(find.byType(MoveField), findsNothing);
      await tester.watchOneMove();
      expect(tester.moves, 'f3');
      expect(find.text('Maia 1500 is thinking'), findsOneWidget);
      // Nobody else can move.
      await tester.tapMoves(['e7e6']);
      expect(tester.moves, isNot(contains('e6')));
      for (var i = 0; i < 3; i++) {
        await tester.watchOneMove();
      }
      await tester.pumpAndSettle();
      expect(tester.moves, 'f3 e5 g4 Qh4#');
      expect(find.text('Black wins'), findsOneWidget);
      expect(find.text('Checkmate'), findsOneWidget);
      expect(sounds.takePlayed(), contains('wood/victory'));
      expect(maia.ratings, [1100, 1500, 1100, 1500]);
      final row = tester.library.state.single;
      expect((row.white, row.black, row.side), ('Comet 1100', 'Maia 1500', null));

      await tester.tapAndSettle(find.text('Rematch'));
      expect(tester.game.game.tags['White'], 'Maia 1500');
      expect(find.text('Maia 1500 is thinking'), findsOneWidget);
      await tester.endGame();
    });

    testWidgets('two levels of Stockfish share one engine', (tester) async {
      await tester.startBots(white: const StockfishOpponent(1), black: const StockfishOpponent(6));
      final first = engine;
      expect(engine.go, 'go depth 1 movetime 100');
      expect(engine.commands, contains('setoption name Skill Level value 0'));
      engine.finish();
      await tester.watchOneMove();
      expect(tester.moves, 'e4');
      expect(engine.go, 'go depth 10 movetime 500');
      expect(engine.commands, contains('setoption name Skill Level value 12'));
      expect(engine.position, endsWith('moves e2e4'));
      engine.finish('c7c5');
      await tester.watchOneMove();
      // The skill is set anew for each of them.
      final weak = engine.commands.where((it) => it == 'setoption name Skill Level value 0');
      expect(weak, hasLength(2));
      expect(engine.go, 'go depth 1 movetime 100');
      engine.finish('g1f3');
      await tester.watchOneMove();
      expect(tester.moves, 'e4 c5 Nf3');
      expect(engine, same(first));
      await tester.endGame();
      expect(first.isClosed, isTrue);
    });

    testWidgets('can be paused, and goes on move by move', (tester) async {
      await tester.startBots(otherMaia: _SlowMaia());
      final slow = maia as _SlowMaia;
      expect(slow.asked, 1);
      await tester.tap(find.byTooltip('Pause'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('White to move'), findsOneWidget);
      // What it still answers is no longer wanted.
      slow.answer('e2e4');
      await tester.pump(const Duration(seconds: 5));
      expect(tester.moves, '');

      // However often somebody taps, it is one move.
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Next move'));
      }
      await tester.pump();
      expect(slow.asked, 2);
      slow.answer('d2d4');
      await tester.pumpAndSettle();
      expect(tester.moves, 'd4');
      expect(find.text('Paused'), findsOneWidget);
      expect(slow.asked, 2);

      await tester.tap(find.byTooltip('Go on'));
      await tester.pump();
      slow.answer('d7d5');
      await tester.watchOneMove();
      expect(tester.moves, 'd4 d5');
      expect(slow.asked, 4);
      // The move that is being thought about is the last one.
      await tester.tap(find.byTooltip('Next move'));
      await tester.pump();
      expect(slow.asked, 4);
      slow.answer('c2c4');
      await tester.watchOneMove();
      await tester.pumpAndSettle();
      expect(tester.moves, 'd4 d5 c4');
      expect(find.text('Paused'), findsOneWidget);
      await tester.endGame();
    });

    testWidgets('has a speed that can be changed', (tester) async {
      await tester.startBots();
      await tester.pump(const Duration(milliseconds: 1400));
      expect(tester.moves, '');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(tester.game.line.moves, hasLength(1));
      await tester.tapAndSettle(find.byTooltip('More'));
      await tester.tapAndSettle(find.text('Fast'));
      expect(tester.container().read(matchSpeedProvider), MatchSpeed.fast);
      // From the next move on.
      await tester.watchOneMove();
      final count = tester.game.line.moves.length;
      await tester.watchOneMove(MatchSpeed.fast);
      await tester.watchOneMove(MatchSpeed.fast);
      expect(tester.game.line.moves, hasLength(count + 2));
      await tester.endGame();
    });

    testWidgets('looking back pauses it', (tester) async {
      // The third is what White thinks of while the user looks back. It comes too late.
      await tester.startBots(moves: ['e2e4', 'e7e5', 'a2a3', 'g1f3']);
      await tester.watchOneMove();
      await tester.watchOneMove();
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(find.text('This is an earlier position'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(tester.moves, 'e4 e5');
      await tester.tapAndSettle(find.text('Back to the game'));
      expect(find.text('Paused'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back'));
      await tester.tap(find.byTooltip('Go on'));
      await tester.watchOneMove();
      expect(tester.moves, 'e4 e5 Nf3');
      expect(tester.game.game.isAtEnd, isTrue);
      await tester.endGame();
    });

    testWidgets('a draw is claimed by itself', (tester) async {
      await tester.startBots(moves: [...knightsOutAndBack, ...knightsOutAndBack]);
      for (var i = 0; i < 8; i++) {
        await tester.watchOneMove();
      }
      await tester.pumpAndSettle();
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('Threefold repetition'), findsOneWidget);
      expect(sounds.takePlayed(), contains('wood/draw'));
    });

    testWidgets('ends after 150 moves', (tester) async {
      final game = _longGame(299);
      expect(drawBetweenBots(game), isNull);
      savedTexts['play.json'] = writePlay(
        PlayState(
          setup: const GameSetup.between(white: _comet, black: _maia, timeControl: null),
          game: game,
          times: const [],
          pace: Pace.paused,
        ),
      );
      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.text('Paused'), findsOneWidget);
      final last = _longGame(300).moves.last.move as NormalMove;
      maia.moves.add(last.uci);
      await tester.tapAndSettle(find.byTooltip('Next move'));
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('Nobody won in 150 moves'), findsOneWidget);
      expect(tester.game.game.tags['Termination'], 'adjudication');
      expect(tester.library.state.single.result, '1/2-1/2');
    });
  });

  group('the evaluation bar', () {
    testWidgets('shows how the match stands, and nothing else helps', (tester) async {
      await tester.openBots();
      final link = find.text('Evaluation bar');
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(link);
      // The games of the user have a switch of their own.
      expect(tester.container().read(playEvaluationBarProvider), isFalse);
      expect(tester.container().read(playFeedbackProvider), isTrue);
      expect(tester.container().read(pauseAtBlundersProvider), isTrue);
      maia.moves.addAll(['f2f3', 'e7e5', 'g2g4']);
      await tester.tap(tester.playButton);
      await tester.pump();
      await tester.pump();
      expect(tester.barScore, isNull);
      await tester.watchOneMove();
      expect(tester.moves, 'f3');
      // The next bot waits for the engine, which looks at the start first.
      expect(engine.go, 'go depth 14 movetime 1000');
      expect(maia.ratings, hasLength(1));
      await tester.say('cp 30', 'e2e4 e7e5');
      expect(engine.position, endsWith('moves f2f3'));
      await tester.say('cp 90', 'e7e5 g2g3');
      expect(tester.barScore, const PawnScore(-90));
      await tester.watchOneMove();
      expect(tester.moves, 'f3 e5');
      // That was the best move, so nobody has to look at it again.
      expect(tester.barScore, const PawnScore(-90));
      expect(tester.questions, 2);
      await tester.watchOneMove();
      expect(tester.moves, 'f3 e5 g4');
      await tester.say('mate 1', 'd8h4');
      expect(tester.barScore, const MateScore(Side.black, 1));
      // A game of the user would wait here, and say why.
      expect(tester.game.isPaused, isFalse);
      expect(find.textContaining('blunder'), findsNothing);
      expect(find.text('Maia 1100 is thinking'), findsOneWidget);
      await tester.endGame();
    });

    testWidgets('keeps up when the match goes on move by move', (tester) async {
      // White thinks of the first when the match is paused, and that comes too late.
      await tester.startBots(hasBar: true, moves: ['e2e4', 'b1a3']);
      await tester.tapAndSettle(find.byTooltip('Pause'));
      await tester.say('cp 30', 'd2d4 d7d5');
      expect(tester.barScore, const PawnScore(30));
      await tester.tapAndSettle(find.byTooltip('Next move'));
      expect(tester.moves, 'Na3');
      await tester.say('cp 10', 'e7e5');
      expect(find.text('Paused'), findsOneWidget);
      expect(tester.barScore, const PawnScore(-10));
      expect(tester.questions, 2);
      // It is about the position that the user looks at.
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(tester.barScore, const PawnScore(30));
      await tester.endGame();
    });

    testWidgets('can be turned on and off during the match', (tester) async {
      // If the app starts one, it takes the place of this one.
      final none = engine = FakeEngine();
      await tester.startBots(moves: ['e2e4', 'e7e5', 'g1f3', 'b8c6']);
      await tester.watchOneMove();
      await tester.tapAndSettle(find.byTooltip('Pause'));
      // Comet and Maia do not need Stockfish.
      expect(engine, same(none));
      expect(find.byType(EvaluationBar), findsNothing);
      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('While you play'), findsNothing);
      await tester.tapAndSettle(find.text('Evaluation bar'));
      // Nobody has to go on to see it.
      await tester.say('cp -20', 'e7e5');
      expect(tester.barScore, const PawnScore(20));
      await tester.chooseFromMenu('Evaluation bar');
      expect(find.byType(EvaluationBar), findsNothing);
      expect(engine.isClosed, isTrue);
      final asked = tester.questions;
      await tester.tap(find.byTooltip('Go on'));
      await tester.watchOneMove();
      await tester.watchOneMove();
      expect(tester.questions, asked);
      await tester.endGame();
    });

    testWidgets('shares the engine with two levels of Stockfish', (tester) async {
      await tester.startBots(
        white: const StockfishOpponent(1),
        black: const StockfishOpponent(6),
        hasBar: true,
      );
      expect(engine.go, 'go depth 1 movetime 100');
      engine.finish();
      await tester.watchOneMove();
      await tester.say('cp 30', 'e2e4 c7c5');
      expect(tester.barScore, const PawnScore(30));
      expect(tester.skills, ['0', '20', '12']);
      expect(engine.go, 'go depth 10 movetime 500');
      engine.finish('c7c5');
      await tester.watchOneMove();
      // Known already, as it was the best move.
      expect(tester.skills, ['0', '20', '12', '0']);
      await tester.endGame();
    });

    testWidgets('needs a download, and the match can do without', (tester) async {
      final downloads = FakeDownloads({Download.maia});
      await tester.openBots(downloads: downloads);
      await tester.container().read(matchBarProvider.notifier).select(true);
      await tester.tapAndSettle(tester.playButton);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tapAndSettle(find.text('Not now'));
      expect(tester.container().read(playProvider), isNull);
      await tester.container().read(matchBarProvider.notifier).select(false);
      await tester.tap(tester.playButton);
      await tester.pump();
      await tester.watchOneMove();
      // Now it is missing in the middle of the match.
      await tester.container().read(matchBarProvider.notifier).select(true);
      // The question comes a few frames later.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(AlertDialog), findsOneWidget);
      final count = tester.game.line.moves.length;
      await tester.tap(find.text('Not now'));
      await tester.pump(const Duration(seconds: 1));
      await tester.watchOneMove();
      await tester.watchOneMove();
      expect(tester.game.hasFailed, isFalse);
      expect(tester.game.line.moves.length, greaterThan(count));
      await tester.endGame();
    });

    testWidgets('does not stop the match when the engine breaks', (tester) async {
      await tester.startBots(hasBar: true);
      await tester.watchOneMove();
      engine.die();
      await tester.watchOneMove();
      await tester.watchOneMove();
      expect(tester.game.hasFailed, isFalse);
      expect(tester.game.line.moves.length, greaterThan(1));
      await tester.endGame();
    });

    testWidgets('does not leave the page hanging when the engine never answers', (tester) async {
      await tester.startBots(hasBar: true);
      await tester.watchOneMove();
      final stuck = engine..isObedient = false;
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(tester.moves, 'Na3');
      expect(find.text('The engine has stopped working.'), findsOneWidget);
      expect(tester.takeException(), isA<TimeoutException>());
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump();
      expect(engine, isNot(same(stuck)));
      await tester.say('cp 30', 'b1a3 e7e5');
      await tester.watchOneMove();
      expect(tester.game.line.moves, hasLength(2));
      await tester.endGame();
    });
  });

  group('only while somebody watches', () {
    testWidgets('it stops on another page, and while the app is hidden', (tester) async {
      await tester.startBots();
      await tester.watchOneMove();
      await tester.openScreen('Settings');
      final count = tester.game.line.moves.length;
      await tester.pump(const Duration(minutes: 5));
      expect(tester.game.line.moves, hasLength(count));
      await tester.openScreen('Play');
      await tester.watchOneMove();
      expect(tester.game.line.moves.length, greaterThan(count));

      final before = tester.game.line.moves.length;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(minutes: 5));
      expect(tester.game.line.moves, hasLength(before));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.watchOneMove();
      expect(tester.game.line.moves.length, greaterThan(before));
      await tester.endGame();
    });

    testWidgets('it goes on after a restart, unless it was paused', (tester) async {
      await tester.startBots();
      await tester.watchOneMove();
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Play');
      final count = tester.game.line.moves.length;
      await tester.watchOneMove();
      expect(tester.game.line.moves.length, greaterThan(count));
      await tester.tapAndSettle(find.byTooltip('Pause'));
      final paused = tester.moves;
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Play');
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('Paused'), findsOneWidget);
      expect(tester.moves, paused);
      await tester.endGame();
    });
  });

  group('a bot that stops working', () {
    testWidgets('can be started again', (tester) async {
      await tester.startBots();
      await tester.watchOneMove();
      maia.isBroken = true;
      await tester.watchOneMove();
      await tester.watchOneMove();
      await tester.pumpAndSettle();
      expect(find.text('The engine has stopped working.'), findsOneWidget);
      expect(tester.takeException(), isStateError);
      final count = tester.game.line.moves.length;
      maia.isBroken = false;
      await tester.tap(find.text('Try again'));
      await tester.watchOneMove();
      expect(tester.game.line.moves, hasLength(count + 1));

      // The other buttons lead on as well.
      maia.isBroken = true;
      await tester.watchOneMove();
      await tester.watchOneMove();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pause'), findsNothing);
      expect(tester.takeException(), isStateError);
      maia.isBroken = false;
      final failed = tester.game.line.moves.length;
      await tester.tapAndSettle(find.byTooltip('Next move'));
      expect(tester.game.line.moves, hasLength(failed + 1));
      expect(find.text('Paused'), findsOneWidget);
      await tester.endGame();
    });

    testWidgets('does not leave the page hanging when it never answers', (tester) async {
      await tester.startBots(white: const StockfishOpponent(8), black: const StockfishOpponent(1));
      final stuck = engine..isObedient = false;
      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Stockfish level 8 is thinking'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('The engine has stopped working.'), findsOneWidget);
      expect(tester.takeException(), isA<TimeoutException>());
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump();
      expect(engine, isNot(same(stuck)));
      expect(stuck.isClosed, isTrue);
      engine.finish();
      await tester.watchOneMove();
      expect(tester.moves, 'e4');
      await tester.endGame();
    });

    testWidgets('is not given up while it is downloaded', (tester) async {
      final downloads = FakeDownloads({Download.maia});
      await tester.openBots(downloads: downloads);
      await tester.tapAndSettle(find.text('Maia').first);
      await tester.tapAndSettle(tester.playButton);
      await tester.watchOneMove();
      expect(tester.game.line.moves, isNotEmpty);
      await tester.openScreen('Settings');
      await tester.container().read(downloadsProvider.notifier).clear(Download.maia);
      await tester.openScreen('Play');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Download'));
      await tester.pump();
      final count = tester.game.line.moves.length;
      // A slow connection.
      await tester.pump(const Duration(minutes: 3));
      expect(tester.game.hasFailed, isFalse);
      downloads.finish(Download.maia);
      await tester.pump(const Duration(seconds: 1));
      await tester.watchOneMove();
      await tester.watchOneMove();
      expect(tester.game.line.moves.length, greaterThan(count));
      await tester.endGame();
    });
  });

  testWidgets('screen readers hear the moves, and nothing in between', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.startBots(moves: ['e2e4', 'b8c6']);
    expect(tester.spoken, 'Comet 1100 is thinking');
    await tester.watchOneMove();
    expect(tester.spoken, 'e4');
    await tester.watchOneMove();
    expect(tester.spoken, 'knight c6');
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(tester.spoken, 'knight c6. Paused. White to move');
    await tester.endGame();
    semantics.dispose();
  });

  test('a long game is one that nobody won', () {
    expect(drawBetweenBots(_longGame(299)), isNull);
    expect(drawBetweenBots(_longGame(300)), EndReason.tooLong);
    expect(drawBetweenBots(Game()), isNull);
    expect(
      drawBetweenBots(Game().playAll([...knightsOutAndBack, ...knightsOutAndBack])),
      EndReason.claim,
    );
  });
}
