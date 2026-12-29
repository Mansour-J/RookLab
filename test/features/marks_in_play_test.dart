import 'dart:async';

import 'package:dartchess/dartchess.dart' show Chess, Position, Square;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/play/bot_manners.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/storage/setting.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/marks.dart';
import '../support/play.dart';

/// A knight that is pinned to its queen, a bishop that nobody defends, and one more knight like that. It is
/// Black's turn.
const _pin = '3qk3/8/5n2/2n3B1/8/8/P7/4K3 b - - 0 1';

/// Both sides threaten mate on the last row.
const _twoRooks = '6k1/1R3ppp/8/3p4/8/8/P2r1PPP/6K1 b - - 0 1';

/// Late enough for the opponent to think about a draw.
const _pawns = '4k3/pppp4/8/8/8/8/PPPP4/4K3 w - - 0 41';

/// Nothing is taken when these are played in turn.
const _moves = ['a2a3', 'b2b3', 'c2c3', 'd2d3', 'a3a4', 'b3b4', 'c3c4', 'd3d4', 'e1e2'];
const _answers = ['a7a6', 'b7b6', 'c7c6', 'd7d6', 'a6a5', 'b6b5', 'c6c5', 'd6d5', 'e8e7'];

extension on WidgetTester {
  /// Whether the engine is busy with the best move of the opponent, and not with that of the user.
  bool get isLookingForThreat => engine.isSearching && engine.position.contains(' b ');

  /// Whether anybody has needed the engine.
  bool get hasEngine => container().read(engineProvider.exists);

  /// Lets the engine finish everything that it has to do. It has the same [score] for all positions of the user,
  /// and takes the first move that there is for the best one of the opponent.
  Future<void> answerAll(String score) async {
    while (engine.isSearching) {
      if (isLookingForThreat) {
        final position = positionFrom(engine.position.split('fen ').last);
        final (from, squares) = position.legalMoves.entries
            .map((entry) => (entry.key, entry.value.squares))
            .firstWhere((entry) => entry.$2.isNotEmpty);
        await judge('cp 0', best: '${from.name}${squares.first.name}');
      } else {
        await judge(score);
      }
    }
  }

  /// Everything that the marks tell the user.
  String get told => '${marks.inWords} $marked $arrows ${marks.lines}';

  Future<void> goBack(int times) async {
    for (var i = 0; i < times; i++) {
      await tapAndSettle(find.byTooltip('Back'));
    }
  }
}

void main() {
  group('a planned move', () {
    testWidgets('gets its squares for itself', (tester) async {
      storeMarks([MarkKind.pin, MarkKind.unsupported], [MarkPlace.playing]);
      await tester.startPlaying(
        from: positionFrom(_pin),
        answers: ['c5d3'],
        switches: {premovesProvider: true},
      );
      final words = tester.boardInWords;
      expect(words, contains('Pin: f6 between g5 and d8'));
      void expectAll({String knight = 'c5'}) {
        expect(tester.marked, {'f6', 'g5', knight});
        expect(tester.marks.lines, hasLength(1));
      }

      expectAll();
      // Until it is planned, there is nothing to make room for.
      await tester.tapAt(tester.centerOf(Square.g5));
      await tester.pump();
      expectAll();
      await tester.tapAt(tester.centerOf(Square.f6));
      await tester.pump();
      expect(tester.game.plannedMove, move('g5f6'));
      expect(tester.marked, {'c5'});
      expect(tester.marks.lines, isEmpty);
      // In words, nothing is in the way of anything.
      expect(tester.boardInWords, words);

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expectAll();

      // After a check it is not legal any more.
      await tester.tapAt(tester.centerOf(Square.g5));
      await tester.tapAt(tester.centerOf(Square.f6));
      await tester.pump();
      expect(tester.marked, {'c5'});
      await tester.waitFor('Nd3+');
      expect(find.text('Your move. The planned one is not legal now'), findsOneWidget);
      // The knight has found a defender.
      expect(tester.marked, {'f6', 'g5'});
      expect(tester.marks.lines, hasLength(1));
    });

    testWidgets('is played before there is anything to say about threats', (tester) async {
      storeMarks([MarkKind.mateThreat], [MarkPlace.playing]);
      Future<void> plan() async {
        await tester.startPlaying(
          from: positionFrom(_twoRooks),
          answers: ['d5d4', 'g7g6'],
          switches: {premovesProvider: true},
        );
        await tester.tapMoves(['h2h3']);
        await tester.waitFor('d4');
        expect(tester.game.plannedMove, isNotNull);
        expect(tester.arrows, isEmpty);
        expect(tester.boardInWords, isNot(contains('Mate threat')));
      }

      await plan();
      await tester.waitFor('d4 h3');
      expect(tester.marks, BoardMarks.none);
      await tester.letOpponentMove();

      // Whoever changes their mind has to know.
      await plan();
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(tester.arrows, ['d2d1']);
      expect(tester.boardInWords, contains('Mate threat'));
      await tester.letOpponentMove();
      expect(tester.moves, 'd4');
      expect(tester.arrows, ['d2d1']);
    });

    testWidgets('does not make the engine start and stop', (tester) async {
      storeMarks([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startPlaying(answers: ['e7e5', 'b8c6'], switches: {premovesProvider: true});
      final started = engine;
      await tester.judge('cp 20', best: 'e7e5');
      expect(tester.arrows, ['e7e5']);
      await tester.tapMoves(['e2e4', 'g1f3']);
      await tester.waitFor('e4 e5');
      expect(tester.arrows, isEmpty);
      await tester.waitFor('e4 e5 Nf3');
      // Nobody could have read the answer.
      expect(tester.questions, 1);

      await tester.waitFor('e4 e5 Nf3 Nc6');
      await tester.pumpAndSettle();
      expect(tester.questions, 2);
      expect(tester.isLookingForThreat, isTrue);
      await tester.judge('cp 20', best: 'g8f6');
      expect(tester.arrows, ['g8f6']);
      expect(engine, same(started));
      expect(engine.isClosed, isFalse);
    });

    testWidgets('that has become illegal leaves time for the best move', (tester) async {
      storeMarks([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startPlaying(answers: ['e7e5'], switches: {premovesProvider: true});
      await tester.answerAll('cp 20');
      await tester.tapMoves(['e2e4', 'e4e5']);
      await tester.letOpponentMove();
      expect(tester.moves, 'e4 e5');
      expect(tester.isLookingForThreat, isTrue);
      await tester.judge('cp 20', best: 'g8f6');
      expect(tester.arrows, ['g8f6']);
    });
  });

  group('playing on from an earlier move', () {
    testWidgets('shows what belongs to the position on the board', (tester) async {
      storeMarks([MarkKind.pin, MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startPlaying(
        from: positionFrom('3qk3/8/5n2/6B1/8/8/P7/4K3 w - - 0 1'),
        answers: ['e8e7', 'd8d7'],
      );
      await tester.judge('cp 0', best: 'f6e4');
      const first = 'Pin: f6 between g5 and d8. Best move of the other side: ';
      expect(tester.boardInWords, contains(first));
      expect(tester.arrows, ['f6e4']);
      await tester.playAndWait(['a2a3']);
      await tester.judge('cp 0', best: 'd8d3');
      expect(tester.boardInWords, contains('Pin: f6 between g5 and e7. '));
      expect(tester.arrows, ['d8d3']);

      await tester.goBack(1);
      expect(tester.boardInWords, endsWith('Pin: f6 between g5 and d8'));
      expect(tester.arrows, isEmpty);
      await tester.goBack(1);
      expect(tester.boardInWords, contains(first));
      expect(tester.arrows, ['f6e4']);
      // That was known already.
      expect(tester.questions, 2);

      // The question does not change the position yet.
      final told = tester.told;
      await tester.tapMoves(['g5h4']);
      expect(find.text('Do you want to play on from here?'), findsOneWidget);
      expect(tester.told, told);
      await tester.tapAndSettle(find.text('Cancel'));
      expect(tester.told, told);

      await tester.tapMoves(['g5h4']);
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play on from here'));
      expect(tester.moves, 'Bh4');
      expect(tester.boardInWords, endsWith('Pin: f6 between h4 and d8'));
      expect(tester.arrows, isEmpty);
      await tester.letOpponentMove();
      expect(tester.moves, 'Bh4 Qd7');
      expect(tester.marks, BoardMarks.none);
      expect(tester.isLookingForThreat, isTrue);
      await tester.judge('cp 0', best: 'd7d3');
      expect(tester.arrows, ['d7d3']);
    });

    testWidgets('looks for the best move in the position on the board only', (tester) async {
      storeMarks([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startPlaying(answers: ['e7e5', 'd7d5']);
      await tester.answerAll('cp 0');
      final first = tester.arrows;
      expect(first, hasLength(1));
      await tester.playAndWait(['e2e4']);
      final last = engine.position;
      expect(tester.isLookingForThreat, isTrue);
      // It has not found anything yet.
      await tester.goBack(2);
      expect(tester.arrows, first);
      expect(engine.isSearching, isFalse);

      await tester.tapAndSettle(find.byTooltip('Forward'));
      await tester.tapAndSettle(find.byTooltip('Forward'));
      expect(tester.isLookingForThreat, isTrue);
      expect(engine.position, last);
      expect(tester.arrows, isEmpty);

      // What was found out about a move that is gone does not come back.
      await tester.goBack(2);
      await tester.tapMoves(['d2d4']);
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play on from here'));
      expect(engine.isSearching, isFalse);
      await tester.letOpponentMove();
      expect(tester.moves, 'd4 d5');
      expect(tester.isLookingForThreat, isTrue);
      expect(engine.position, isNot(last));
    });
  });

  group('while the opponent judges how it stands', () {
    testWidgets('the best move waits', (tester) async {
      storeMarks([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startPlaying(from: positionFrom(_pawns), answers: _answers);
      for (final (turn, played) in _moves.take(7).indexed) {
        expect((engine.isSearching, tester.isLookingForThreat), (true, false));
        await tester.judge('cp 0');
        expect(tester.arrows, isEmpty);
        expect(tester.isLookingForThreat, isTrue);
        await tester.judge('cp 0', best: _answers[turn]);
        expect(tester.arrows, [_answers[turn]]);
        expect(engine.isSearching, isFalse);
        await tester.playAndWait([played]);
      }
      await tester.judge('cp 0');
      expect(find.text('Maia 1500 offers a draw'), findsOneWidget);

      // Now there is nothing to judge for a while. The engine is still needed.
      await tester.judge('cp 0', best: _answers[7]);
      await tester.playAndWait([_moves[7]]);
      expect(engine.isClosed, isFalse);
      expect(tester.isLookingForThreat, isTrue);
    });

    testWidgets('the best move waits for the answer to an offer, too', (tester) async {
      storeMarks([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startPlaying();
      expect(tester.isLookingForThreat, isTrue);
      unawaited(tester.play.offerDraw());
      await tester.pump();
      await tester.pump();
      expect((engine.isSearching, tester.isLookingForThreat), (true, false));
      await tester.judge('cp 0');
      await tester.letOpponentMove();
      expect(tester.game.draw, DrawTalk.tooEarly);
      expect(tester.isLookingForThreat, isTrue);
      await tester.judge('cp 0', best: 'e7e5');
      expect(tester.arrows, ['e7e5']);
    });

    testWidgets('nobody finds out before it offers a draw or resigns', (tester) async {
      Future<List<String>> whatIsTold(
        SettingProvider<bool> manners, {
        required bool isOn,
        required Position from,
        required String score,
        required int turns,
      }) async {
        storeMarks(MarkKind.values, [MarkPlace.playing]);
        await tester.startPlaying(
          from: from,
          answers: _answers,
          switches: {botsOfferDrawsProvider: false, manners: isOn},
        );
        final told = <String>[];
        for (final move in _moves.take(turns)) {
          await tester.answerAll(score);
          told.add(tester.told);
          await tester.tapMoves([move]);
          told.add(tester.told);
          // It looks at the last move before it resigns.
          if (engine.isSearching) await tester.judge('cp -1400');
          expect(tester.told, told.last);
          await tester.letOpponentMove();
        }
        if (tester.game.end == null) {
          await tester.answerAll(score);
          told.add(tester.told);
        }
        return told;
      }

      final quiet = await whatIsTold(
        botsOfferDrawsProvider,
        isOn: false,
        from: positionFrom(_pawns),
        score: 'cp 0',
        turns: 7,
      );
      expect(tester.game.draw, isNull);
      final offering = await whatIsTold(
        botsOfferDrawsProvider,
        isOn: true,
        from: positionFrom(_pawns),
        score: 'cp 0',
        turns: 7,
      );
      expect(tester.game.draw, DrawTalk.offered);
      expect(offering, quiet);
      // There was something to see whenever the user had to move, and it was not always the same.
      final turns = quiet.where((told) => told.contains('Best move of the other side'));
      expect(turns, hasLength(8));
      expect(turns.toSet(), hasLength(greaterThan(4)));

      final fighting = await whatIsTold(
        botsResignProvider,
        isOn: false,
        from: Chess.initial,
        score: 'cp 1400',
        turns: 3,
      );
      expect(tester.game.end, isNull);
      final resigning = await whatIsTold(
        botsResignProvider,
        isOn: true,
        from: Chess.initial,
        score: 'cp 1400',
        turns: 3,
      );
      expect(tester.game.end?.reason, EndReason.resignation);
      expect(resigning, fighting.take(6));
    });

    testWidgets('there is nothing to see in a game without help', (tester) async {
      storeMarks(MarkKind.values, [MarkPlace.playing]);
      await tester.startPlaying(from: positionFrom(_pawns), answers: _answers, hasHelp: false);
      for (final move in _moves.take(7)) {
        expect(tester.marks, BoardMarks.none);
        await tester.judge('cp 0');
        // It is only the opponent who asks.
        expect(engine.isSearching, isFalse);
        await tester.playAndWait([move]);
      }
      await tester.judge('cp 0');
      expect(tester.marks, BoardMarks.none);
      await tester.tapAndSettle(find.text('Accept'));
      expect(tester.game.end?.reason, EndReason.agreement);
      expect(tester.marks.signs, isNotEmpty);
      expect(tester.isLookingForThreat, isTrue);
    });
  });

  group('the engine', () {
    testWidgets('is not started by marks that need only the rules', (tester) async {
      storeMarks([MarkKind.pin, MarkKind.unsupported], [MarkPlace.playing]);
      await tester.startPlaying(from: positionFrom(_pin), answers: ['e8e7', 'c5e4']);
      await tester.letOpponentMove();
      expect(tester.marked, isNotEmpty);
      await tester.playAndWait(['a2a3']);
      expect(tester.hasEngine, isFalse);
      await tester.stopPlaying();

      // Nor asked for more when the opponent has started it.
      storeMarks([MarkKind.passedPawn, MarkKind.mobility], [MarkPlace.playing]);
      await tester.startPlaying(from: positionFrom(_pawns), answers: _answers);
      for (final (turn, move) in _moves.take(3).indexed) {
        await tester.judge('cp 0');
        expect(tester.questions, turn + 1);
        expect(engine.isSearching, isFalse);
        await tester.playAndWait([move]);
      }
    });

    testWidgets('does not judge because it looks for the best move', (tester) async {
      storeMarks([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startPlaying(answers: _answers);
      for (final (turn, move) in _moves.take(4).indexed) {
        expect(tester.isLookingForThreat, isTrue);
        await tester.judge('cp 0', best: _answers[turn]);
        expect(tester.questions, turn + 1);
        expect(engine.isSearching, isFalse);
        await tester.playAndWait([move]);
      }
      expect(tester.game.coach.found, isEmpty);
    });

    testWidgets('is not needed for anything if it is not there', (tester) async {
      storeMarks(MarkKind.values, [MarkPlace.playing]);
      await tester.startPlaying(
        downloads: FakeDownloads({Download.maia}),
        from: positionFrom(_pin),
        answers: ['e8e7', 'c5e4'],
        switches: {botsResignProvider: true, premovesProvider: true},
      );
      await tester.letOpponentMove();
      expect(tester.marked, contains('f6'));
      await tester.playAndWait(['a2a3']);
      expect(tester.marked, contains('f6'));
      expect(tester.hasEngine, isFalse);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.boardInWords, isNot(contains('Best move of the other side')));
    });
  });

  group('when nobody in particular is the user', () {
    testWidgets('nobody at the board is told what they threaten themselves', (tester) async {
      const maia = MaiaOpponent(1500);
      for (final (white, black, isTold) in const [
        (Person(), maia, false),
        (maia, Person(), true),
        // They look at the same board.
        (Person(), Person(), false),
        (maia, maia, true),
      ]) {
        storeMarks([MarkKind.mateThreat, MarkKind.unsupported], [MarkPlace.playing]);
        await tester.startApp();
        await tester.openScreen('Play');
        // White threatens mate, and Black has to do something about it.
        tester.play.start(
          GameSetup.between(white: white, black: black, timeControl: null),
          userName: 'You',
          from: positionFrom(_twoRooks),
        );
        await tester.pump();
        expect(tester.arrows, isTold ? ['b7b8'] : isEmpty);
        expect(tester.marked, containsAll(['b7', 'd2']));
        await tester.stopPlaying();
        // For as long as one bot waits for another.
        await tester.pump(const Duration(minutes: 1));
      }
    });

    testWidgets('two people need no engine, also after some moves', (tester) async {
      storeMarks(MarkKind.values, [MarkPlace.playing]);
      await tester.startApp();
      await tester.openScreen('Play');
      tester.play.start(
        const GameSetup.between(white: Person(), black: Person(), timeControl: null),
        userName: 'You',
      );
      await tester.pumpAndSettle();
      await tester.tapMoves(['e2e4', 'd7d5']);
      expect(tester.moves, 'e4 d5');
      expect(tester.marked, contains('e4'));
      expect(tester.arrows, isEmpty);
      expect(tester.hasEngine, isFalse);
    });
  });
}
