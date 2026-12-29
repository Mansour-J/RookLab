// Much of what can happen in a game is about one user and one opponent. This is what two people and two bots get
// of it, and what not.
import 'dart:async';

import 'package:dartchess/dartchess.dart' hide Move;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/clock_picker.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/pasted_start.dart';
import 'package:rooklab/features/play/play_options.dart';
import 'package:rooklab/features/play/record_tile.dart';
import 'package:rooklab/library/bot_records.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/engine.dart';
import '../support/games.dart';
import '../support/play.dart';

const _maia = MaiaOpponent(1500);
const _comet = CharacterOpponent(Character.comet, 1100);

final _use = find.widgetWithText(FilledButton, 'Use this position');
final _play = find.widgetWithText(FilledButton, 'Play');

extension on WidgetTester {
  /// Starts a game in which nobody in particular is the user, who wants everything that there is.
  Future<void> startBetween(
    Player white,
    Player black, {
    Position from = Chess.initial,
    Size screen = Screens.phone,
    List<String> answers = const [],
    bool hasMatchBar = false,
  }) async {
    await startApp(screen: screen);
    maia.moves.addAll(answers);
    for (final setting in [
      premovesProvider,
      botsResignProvider,
      botsOfferDrawsProvider,
      asksToPlayOnProvider,
      playFeedbackProvider,
      if (hasMatchBar) matchBarProvider,
    ]) {
      await choose(setting, true);
    }
    await openScreen('Play');
    play.start(
      GameSetup.between(white: white, black: black, timeControl: null),
      userName: 'You',
      from: from,
    );
    await pump();
    await pump();
  }

  /// Gives a bot the time that a move takes.
  Future<void> watchOneMove() async {
    await pump(MatchSpeed.normal.shortestMove);
    await pump();
    await pump();
  }

  /// Goes to the choices for a game of the [kind], and pastes [text] as the start.
  Future<void> paste(String kind, String text, {Size screen = Screens.phone}) async {
    FakeClipboard(binding.defaultBinaryMessenger).text = text;
    await startApp(screen: screen);
    await openScreen('Play');
    await tapAndSettle(find.text(kind));
    await openPastedStart();
    await tapAndSettle(_use);
  }

  Future<void> openPastedStart() async {
    final choices = find.byType(ListView);
    await scrollUntilVisible(
      find.byType(PastedStart),
      100,
      scrollable: find.descendant(of: choices, matching: find.byType(Scrollable)).first,
    );
    await pumpAndSettle();
    await tapAndSettle(find.byType(PastedStart));
  }

  BoardView get board => widget(find.byType(BoardView));
}

void main() {
  group('two people', () {
    testWidgets('get nothing that is about an opponent', (tester) async {
      // If the app starts one, it takes the place of this one.
      final none = engine = FakeEngine();
      await tester.startBetween(const Person('Ada'), const Person('Charles'));
      await tester.tapMoves(['e2e4', 'e7e5', 'g1f3']);
      // It is always the turn of somebody at the board, so nobody can plan ahead.
      expect(tester.board.onPremove, isNull);
      expect(tester.board.onMove, isNotNull);

      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('Agree on a draw'), findsOneWidget);
      expect(find.text('Offer a draw'), findsNothing);
      await tester.pressKey(LogicalKeyboardKey.escape);
      unawaited(tester.play.offerDraw());
      tester.play.acceptDraw();
      await tester.pumpAndSettle();
      expect((tester.game.draw, tester.game.end), (null, null));
      expect(engine, same(none));
    });

    testWidgets('have to take back to play on from an earlier move', (tester) async {
      await tester.startBetween(const Person('Ada'), const Person('Charles'));
      await tester.tapMoves(['e2e4', 'e7e5', 'g1f3']);
      for (var i = 0; i < 2; i++) {
        await tester.tapAndSettle(find.byTooltip('Back'));
      }
      expect(find.text('This is an earlier position'), findsOneWidget);
      expect(tester.board.onMove, isNull);
      await tester.tapMoves(['d7d5']);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.moves, 'e4 e5 Nf3');

      await tester.tapAndSettle(find.text('Back to the game'));
      for (var i = 0; i < 2; i++) {
        await tester.tapAndSettle(find.byTooltip('Take back'));
      }
      await tester.tapMoves(['d7d5']);
      expect(tester.moves, 'e4 d5');
    });

    testWidgets('have no record against each other', (tester) async {
      await tester.startBetween(const Person('Ada'), const Person('Maia 1500'));
      await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      expect(find.text('Black wins'), findsOneWidget);
      expect(tester.library.state, hasLength(1));
      expect(tester.container().read(botRecordsProvider), isEmpty);
    });

    testWidgets('can have any clock', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Play');
      await tester.tapAndSettle(find.text('Two players'));
      final clock = find.byType(ClockPicker);
      await tester.tapAndSettle(find.descendant(of: clock, matching: find.text('3+2')));
      await tester.tapAndSettle(find.descendant(of: clock, matching: find.text('Other clock')));
      await tester.tapAndSettle(find.byTooltip('One minute more'));
      await tester.tapAndSettle(find.text('Use this clock'));
      await tester.tapAndSettle(_play);
      expect(find.text('4:00'), findsNWidgets(2));
      expect(tester.game.setup.timeControl, const TimeControl(4, 2));
      await tester.stopPlaying();
    });

    testWidgets('can begin in a pasted position, whoever has to move', (tester) async {
      const fen = '4k3/8/8/8/8/8/4P3/4K3 b - - 5 40';
      await tester.paste('Two players', fen);
      expect(tester.getRect(find.byType(MiniBoard)).top, greaterThan(0));
      expect(find.text('Black to move'), findsOneWidget);
      // There is nothing more to choose about the start.
      expect(find.text('Chess960', skipOffstage: false), findsNothing);
      expect(find.byType(PastedStart, skipOffstage: false), findsNothing);
      await tester.tapAndSettle(_play);
      expect(tester.orientation, Side.white);
      expect(tester.game.line.position.fen, fen);
      await tester.tapMoves(['e8e7', 'e2e4']);
      expect(tester.moves, 'Ke7 e4');
    });

    testWidgets('can drop the pasted position again', (tester) async {
      await tester.paste('Two players', '1. e4 e5 2. Nf3');
      expect(find.byType(MiniBoard), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Cancel'));
      expect(find.byType(MiniBoard), findsNothing);
      await tester.tapAndSettle(_play);
      expect(tester.game.line.position, Chess.initial);
    });
  });

  group('two bots', () {
    testWidgets('play until mate, and have no record either', (tester) async {
      final none = engine = FakeEngine();
      await tester.startBetween(
        _comet,
        _maia,
        from: positionFrom('r7/8/8/8/8/6k1/8/7K w - - 0 60'),
        answers: ['h1g1', 'a8a1'],
      );
      expect(tester.board.onPremove, isNull);
      await tester.watchOneMove();
      await tester.watchOneMove();
      await tester.pumpAndSettle();
      expect(tester.moves, 'Kg1 Ra1#');
      expect(find.text('Black wins'), findsOneWidget);
      expect(tester.library.state, hasLength(1));
      expect(tester.container().read(botRecordsProvider), isEmpty);
      // Nobody had to know how they stood.
      expect(engine, same(none));
    });

    testWidgets('neither resign nor talk about a draw', (tester) async {
      await tester.startBetween(
        _comet,
        _maia,
        from: positionFrom('7k/8/8/8/8/8/r7/7K w - - 0 60'),
        answers: ['h1g1', 'h8g8', 'g1h1', 'g8f8', 'h1g1', 'f8e8', 'g1h1', 'e8d8'],
        hasMatchBar: true,
      );
      await tester.watchOneMove();
      // An opponent of the user would give up long before the end of this.
      await tester.judge('cp -2000');
      for (var i = 0; i < 7; i++) {
        await tester.judge(tester.game.line.position.turn == Side.white ? 'cp -2000' : 'cp 2000');
        await tester.watchOneMove();
        expect((tester.game.end, tester.game.draw), (null, null));
      }
      expect(tester.moves, 'Kg1 Kg8 Kh1 Kf8 Kg1 Ke8 Kh1 Kd8');
      unawaited(tester.play.offerDraw());
      await tester.pumpAndSettle();
      expect(tester.game.draw, isNull);

      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('Offer a draw'), findsNothing);
      await tester.pressKey(LogicalKeyboardKey.escape);
      // Looking back stops the match, and nothing can be played there.
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.text('This is an earlier position'), findsOneWidget);
      expect(tester.board.onMove, isNull);
      await tester.stopPlaying();
    });

    testWidgets('can begin in a pasted position, which not all of them know', (tester) async {
      final start = Chess960.start(0);
      await tester.paste('Two bots', start.fen);
      final warning = find.textContaining('only Stockfish knows');
      final [white, black] = [for (final side in Side.values) botChoices[side]!.kind];
      for (final (forWhite, forBlack) in [
        (OpponentKind.maia, OpponentKind.stockfish),
        (OpponentKind.stockfish, OpponentKind.bots),
        (OpponentKind.maia, OpponentKind.bots),
      ]) {
        await tester.choose(white, forWhite);
        await tester.choose(black, forBlack);
        expect(warning, findsOneWidget, reason: '$forWhite and $forBlack');
      }
      await tester.choose(white, OpponentKind.stockfish);
      await tester.choose(black, OpponentKind.stockfish);
      expect(warning, findsNothing);
      expect(find.text('White to move'), findsOneWidget);
      await tester.tap(_play);
      await tester.pump();
      await tester.pump();
      expect(engine.position, 'position fen ${start.fen}');
      await tester.stopPlaying();
      // A bot does not answer sooner, even if nobody waits for it any more.
      await tester.pump(MatchSpeed.normal.shortestMove);
    });
  });

  group('the page before a game', () {
    testWidgets('leads to a pasted start for everybody', (tester) async {
      for (final screen in [Screens.phone, Screens.phoneSideways]) {
        await tester.startApp(screen: screen);
        await tester.openScreen('Play');
        for (final kind in ['Computer', 'Two players', 'Two bots']) {
          await tester.tapAndSettle(find.text(kind));
          await tester.openPastedStart();
          expect(_use, findsOneWidget, reason: '$kind on $screen');
          await tester.tapAndSettle(find.text('Cancel'));
          await tester.dragUntilVisible(
            find.text(kind),
            find.byType(ListView),
            const Offset(0, 300),
          );
          await tester.pumpAndSettle();
        }
      }
    });

    testWidgets('has a record only for the opponent of the user', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Play');
      final record = find.byType(RecordTile, skipOffstage: false);
      expect(record, findsOneWidget);
      for (final kind in ['Two players', 'Two bots']) {
        await tester.tapAndSettle(find.text(kind));
        expect(record, findsNothing, reason: kind);
      }
    });
  });

  testWidgets('the page “While you play” says which games it is about', (tester) async {
    await tester.startApp();
    await tester.openAt(PlayOptions.path);
    expect(find.text('For games against the computer'), findsOneWidget);
  });
}
