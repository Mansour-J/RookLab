import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/settings/mark_examples.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_look.dart';
import 'package:rooklab/marks/mark_settings.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/every_screen.dart';
import '../support/games.dart';

/// A knight that is pinned to its queen.
const _pin = '3qk3/8/5n2/6B1/8/8/P7/4K3 w - - 0 1';

/// The queen can take the pawn on f7, but then it is lost.
const _beforeBlunder = 'r1bqkbnr/pppp1ppp/2n5/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR w KQkq - 2 3';

/// Both sides threaten mate on the last row.
const _twoRooks = '6k1/1R3ppp/8/3p4/8/8/P2r1PPP/6K1 w - - 0 1';

/// As if the user had turned these on.
void _store(Iterable<MarkKind> kinds, Iterable<MarkPlace> places) => storePreferences({
  'marks.kinds': kinds.where((it) => it != MarkKind.bestMove).map((it) => it.name).join(','),
  'marks.places': places.map((it) => it.name).join(','),
  if (kinds.contains(MarkKind.bestMove)) 'engine.threat': 'shown',
});

extension on WidgetTester {
  BoardMarks get marks => widget<BoardView>(find.byType(BoardView)).marks;

  /// The squares with a sign.
  Set<String> get marked => {for (final square in marks.signs.keys) square.name};

  List<String> get arrows => [
    for (final (:from, :to, color: _) in marks.moves) '${from.name}${to.name}',
  ];

  /// What the coach points at.
  Move? get warning => widget<BoardView>(find.byType(BoardView)).warning;

  /// What a screen reader says about the board.
  String get boardInWords => getSemantics(find.byType(BoardView)).label;

  String get location => container().read(routerProvider).state.uri.path;

  bool isOn(String label) =>
      widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label)).value;

  Future<void> turn(String label) => _tapInList(find.widgetWithText(SwitchListTile, label));

  Future<void> follow(String link) => _tapInList(find.widgetWithText(ListTile, link));

  /// Taps the first of [tiles], which can be further down in the list.
  Future<void> _tapInList(Finder tiles) async {
    for (var i = 0; i < 20 && tiles.evaluate().isEmpty; i++) {
      await drag(find.byType(Scrollable).last, const Offset(0, -200));
      await pumpAndSettle();
    }
    await ensureVisible(tiles.first);
    await pumpAndSettle();
    await tapAndSettle(tiles.first);
  }

  PlayController get play => container().read(playProvider.notifier);

  int get movesPlayed => container().read(playProvider)!.game.moves.length;

  Future<void> startGame({
    String fen = kInitialFEN,
    Opponent opponent = const MaiaOpponent(1500),
    Side side = Side.white,
    bool hasHelp = true,
    bool hasComments = false,
    bool pausesAtBlunders = false,
    bool judgesOpponent = false,
    TimeControl? timeControl,
  }) async {
    for (final (setting, isOn) in [
      (playFeedbackProvider, hasComments),
      (pauseAtBlundersProvider, pausesAtBlunders),
      (judgeOpponentProvider, judgesOpponent),
    ]) {
      await container().read(setting.notifier).select(isOn);
    }
    await openScreen('Play');
    play.start(
      GameSetup(opponent: opponent, side: side, timeControl: timeControl, hasHelp: hasHelp),
      userName: 'You',
      from: positionFrom(fen),
    );
    await pumpAndSettle();
  }

  /// A test may not leave a timer behind.
  Future<void> endGame() async {
    play.close();
    await pumpAndSettle();
  }

  /// Gives the opponent the time that it always takes.
  Future<void> letOpponentMove() async {
    await pump(const Duration(milliseconds: 700));
    await pumpAndSettle();
  }

  /// Lets the engine find [move], whatever it is looking for.
  Future<void> finishSearch(String move, {String score = 'cp 20'}) async {
    engine
      ..report(14, ['$score pv $move'])
      ..finish(move);
    await pumpAndSettle();
  }
}

void main() {
  group('on the analysis board', () {
    testWidgets('there are none until the user wants them', (tester) async {
      await tester.startApp();
      await tester.show(gameFrom(_pin));
      expect(tester.marks, BoardMarks.none);
      final before = tester.boardInWords;

      await tester.chooseFromMenu('Threats and key elements');
      expect(tester.location, '/board/marks');
      expect(tester.isOn('On the analysis board'), isFalse);
      await tester.turn('Pin');
      await tester.tapAndSettle(find.byType(BackButton));
      expect(tester.marked, {'f6'});
      expect(tester.boardInWords, '$before. Pin: f6 between g5 and d8');
    });

    testWidgets('they follow the moves', (tester) async {
      _store([MarkKind.pin], [MarkPlace.analysing]);
      await tester.startApp();
      await tester.show(gameFrom(_pin));
      await tester.tapMoves(['g5h4', 'e8d7']);
      expect(tester.marked, {'f6'});
      expect(tester.boardInWords, contains('Pin: f6 between h4 and d8'));
      await tester.tapMoves(['h4f6']);
      expect(tester.marks, BoardMarks.none);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(tester.marked, {'f6'});
      await tester.chooseFromMenu('New game');
      expect(tester.marks, BoardMarks.none);
    });

    testWidgets('they are worked out once, and not while a piece is dragged', (tester) async {
      _store(MarkKind.values, [MarkPlace.analysing]);
      await tester.startApp();
      await tester.show(gameFrom(_pin));
      await tester.finishSearch('f6e4');
      final marks = tester.marks;
      expect(marks.signs, isNotEmpty);
      expect(marks.moves, isNotEmpty);

      final finger = await tester.startGesture(tester.centerOf(Square.g5));
      for (final square in [Square.f4, Square.e3, Square.d2]) {
        await finger.moveTo(tester.centerOf(square));
        await tester.pump();
        expect(tester.marks, same(marks));
      }
      await finger.cancel();
      await tester.pumpAndSettle();
      // Turning the board draws it again.
      await tester.pressKey(LogicalKeyboardKey.keyF, [LogicalKeyboardKey.controlLeft]);
      expect(tester.orientation, Side.black);
      expect(tester.marks, same(marks));
    });

    testWidgets('what the engine finds in passing is not taken for the best move', (tester) async {
      _store([MarkKind.bestMove], [MarkPlace.analysing]);
      await tester.startApp();
      await tester.show(gameFrom(kInitialFEN, ['e2e4', 'e7e5']).toStart());
      await tester.finishSearch('b8c6');
      engine.isObedient = false;
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      engine.report(3, ['cp 20 pv a2a3']);
      await tester.pump();
      // The next position, before the engine is done with this one.
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      engine
        ..isObedient = true
        ..finish('a2a3');
      await tester.finishSearch('g8f6');
      expect(tester.arrows, ['g8f6']);

      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(tester.arrows, isEmpty);
      expect(engine.isSearching, isTrue);
      await tester.finishSearch('d2d4');
      expect(tester.arrows, ['d2d4']);
    });

    testWidgets('the best move is still looked for after a visit to another page', (tester) async {
      _store([MarkKind.bestMove], [MarkPlace.analysing]);
      await tester.startApp();
      await tester.openAt('/settings');
      await tester.openBoard();
      expect(engine.isSearching, isTrue);
      await tester.finishSearch('e7e5');
      expect(tester.arrows, ['e7e5']);
      final searches = engine.commands.where((it) => it.startsWith('go')).length;
      await tester.openAt('/settings');
      await tester.openBoard();
      expect(tester.arrows, ['e7e5']);
      expect(engine.commands.where((it) => it.startsWith('go')), hasLength(searches));
    });

    testWidgets('there are none when the game is over', (tester) async {
      _store(MarkKind.values, [MarkPlace.analysing]);
      await tester.startApp();
      await tester.show(gameFrom('4k3/8/8/3n4/8/2N5/PP6/4K3 w - - 0 1'));
      expect(tester.marked, isNotEmpty);
      // The rules allow no more than 75 moves without a capture or a pawn move.
      await tester.show(gameFrom('4k3/8/8/3n4/8/2N5/PP6/4K3 w - - 150 90'));
      expect(tester.marks, BoardMarks.none);
      expect(find.text('No threat here'), findsOneWidget);
    });

    testWidgets('Chess960 and promotions are no problem', (tester) async {
      _store(MarkKind.values, [MarkPlace.analysing]);
      await tester.startApp();
      await tester.chooseFromMenu('New Chess960 game');
      expect(tester.marked, isNotEmpty);
      await tester.show(gameFrom('6k1/P4ppp/8/8/8/8/5PPP/6K1 b - - 0 1'));
      expect(tester.boardInWords, contains('Mate threat: a8, promotes to queen, checkmate'));
      expect(tester.arrows, ['a7a8']);
    });

    testWidgets('showing the threat turns on the best move there', (tester) async {
      _store([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startApp();
      await tester.show(gameFrom(kInitialFEN, ['e2e4']));
      expect(tester.arrows, isEmpty);
      await tester.chooseFromMenu('Show the threat');
      await tester.finishSearch('d2d4');
      expect(tester.arrows, ['d2d4']);
      expect(tester.boardInWords, endsWith('. Best move of the other side: d4'));
      expect(tester.container().read(markSettingsProvider).places, {
        MarkPlace.playing,
        MarkPlace.analysing,
      });
      await tester.chooseFromMenu('Show the threat');
      expect(tester.arrows, isEmpty);
      expect(tester.container().read(markSettingsProvider).kinds, isEmpty);
    });
  });

  group('in a game', () {
    testWidgets('they are only shown if the user wants them there', (tester) async {
      _store([MarkKind.pin], [MarkPlace.analysing, MarkPlace.retrying]);
      await tester.startApp();
      await tester.startGame(fen: _pin);
      expect(tester.marks, BoardMarks.none);

      await tester.openAt('/settings/marks');
      await tester.tapAndSettle(find.text('While you play'));
      await tester.openScreen('Play');
      expect(tester.marked, {'f6'});
      // Also in the position before.
      maia.moves.add('e8e7');
      await tester.tapMoves(['g5f6']);
      await tester.letOpponentMove();
      expect(tester.marks, BoardMarks.none);
      await tester.pressKey(LogicalKeyboardKey.home);
      expect(tester.marked, {'f6'});
      await tester.endGame();
    });

    testWidgets('what the user threatens is no news', (tester) async {
      _store([MarkKind.mateThreat, MarkKind.unsupported], MarkPlace.values);
      await tester.startApp();
      await tester.startGame(fen: _twoRooks);
      expect(tester.arrows, ['d2d1']);
      expect(tester.marked, {'g1', 'b7', 'd2'});

      // The pawn makes room for the king, and now it is only White who threatens mate.
      maia.moves.add('h7h6');
      await tester.tapMoves(['h2h3']);
      await tester.pump();
      expect(tester.arrows, isEmpty);
      expect(tester.marked, {'b7', 'd2'});
      await tester.letOpponentMove();
      expect(tester.arrows, isEmpty);
      await tester.endGame();

      // The analysis board is for both sides.
      await tester.openBoard();
      await tester.show(gameFrom(_twoRooks, ['h2h3']));
      expect(tester.arrows, ['b7b8']);
    });

    testWidgets('the best move of the opponent waits for everything else', (tester) async {
      _store([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startApp();
      await tester.startGame();
      final started = engine;
      expect(engine.go, startsWith('go depth 14'));
      expect(engine.position, contains(' b '));

      // Whoever wants a hint does not wait for it.
      await tester.tapAndSettle(find.byTooltip('Hint'));
      expect(engine.position, isNot(contains(' b ')));
      await tester.finishSearch('g1f3');
      expect(find.textContaining('knight'), findsWidgets);
      expect(engine.position, contains(' b '));
      await tester.finishSearch('e7e5');
      expect(tester.arrows, ['e7e5']);
      expect(tester.boardInWords, endsWith('Best move of the other side: e5'));

      // While the opponent thinks, it would be a hint for the user.
      final commands = engine.commands.length;
      await tester.tapMoves(['d2d4']);
      expect(tester.movesPlayed, 1);
      expect(tester.arrows, isEmpty);
      expect(engine.commands.skip(commands).where((it) => it.startsWith('go')), isEmpty);
      await tester.letOpponentMove();
      expect(tester.movesPlayed, 2);
      expect(engine.isSearching, isTrue);
      expect(engine.position, contains(' b '));
      expect(tester.arrows, isEmpty);

      // Whoever moves before it is found does not get it later.
      await tester.tapMoves(['c2c4']);
      expect(tester.movesPlayed, 3);
      expect(engine.isSearching, isFalse);
      expect(tester.arrows, isEmpty);
      await tester.letOpponentMove();
      await tester.finishSearch('g8f6');
      expect(tester.arrows, ['g8f6']);

      // It is the same engine all the time, until the game is over.
      expect(engine, same(started));
      expect(engine.isClosed, isFalse);
      await tester.endGame();
      expect(engine.isClosed, isTrue);
    });

    testWidgets('comments on the moves of the user come first', (tester) async {
      _store([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startApp();
      await tester.startGame(hasComments: true);
      // How good the position is, to compare the move with.
      expect(engine.position, contains(' w '));
      await tester.finishSearch('e2e4');
      expect(engine.position, contains(' b '));
      expect(tester.arrows, isEmpty);
      await tester.finishSearch('e7e5');
      expect(tester.arrows, ['e7e5']);

      await tester.tapMoves(['f2f3']);
      engine
        ..report(14, ['cp 250 pv e7e5'])
        ..finish('e7e5');
      await tester.letOpponentMove();
      expect(find.textContaining('e4'), findsWidgets);
      await tester.endGame();
    });

    testWidgets('it waits until the coach knows both positions', (tester) async {
      _store([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startApp();
      maia.moves.add('e2e4');
      await tester.startGame(side: Side.black, judgesOpponent: true);
      await tester.letOpponentMove();
      expect(engine.position, endsWith('moves e2e4'));
      await tester.finishSearch('e7e5');
      expect(engine.position, endsWith('RNBQKBNR w KQkq - 0 1'), reason: 'to compare it with');
      expect(engine.position, isNot(contains('/4P3/')));
      expect(tester.arrows, isEmpty);
      await tester.finishSearch('d2d4');
      expect(find.textContaining('e4'), findsWidgets);

      // Now the position on the board, as if it were White's turn again.
      expect(engine.position, endsWith('/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 1'));
      await tester.finishSearch('d2d4');
      expect(tester.arrows, ['d2d4']);
      await tester.endGame();
    });

    testWidgets('they make way while the coach points at something', (tester) async {
      _store([MarkKind.undefended, MarkKind.unsupported, MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startApp();
      await tester.startGame(fen: _beforeBlunder, pausesAtBlunders: true);
      await tester.finishSearch('g1f3');
      expect(tester.marked, isNotEmpty);

      // The coach is not held up by a search that has only begun.
      expect(engine.position, contains(' b '));
      await tester.tapMoves(['h5f7']);
      expect(engine.position, endsWith('moves h5f7'));
      expect(tester.marked, contains('f7'));
      await tester.finishSearch('e8f7', score: 'cp 900');
      await tester.letOpponentMove();
      expect(tester.warning, const NormalMove(from: Square.e8, to: Square.f7));
      expect(tester.marks, BoardMarks.none);
      expect(engine.isSearching, isFalse);
      await tester.tapAndSettle(find.text('Show the best move'));
      expect(tester.marks, BoardMarks.none);
      expect(engine.isSearching, isFalse);

      maia.moves.add('e8f7');
      await tester.tapAndSettle(find.byTooltip('Play on'));
      await tester.letOpponentMove();
      expect(tester.movesPlayed, 2);
      expect(tester.marked, isNotEmpty);
      // First the coach, then the best move of the other side.
      expect(engine.position, endsWith('moves h5f7 e8f7'));
      await tester.finishSearch('g1f3');
      expect(engine.position, contains(' b '));
      await tester.finishSearch('d7d5');
      expect(tester.arrows, ['d7d5']);
      await tester.endGame();
    });

    testWidgets('during a pause they are there again on other positions', (tester) async {
      _store([MarkKind.unsupported], [MarkPlace.playing]);
      await tester.startApp();
      maia.moves.add('a7a6');
      await tester.startGame(fen: _beforeBlunder, pausesAtBlunders: true);
      await tester.finishSearch('g1f3');
      await tester.tapMoves(['g1f3']);
      await tester.letOpponentMove();
      await tester.finishSearch('d2d4');
      await tester.tapMoves(['h5f7']);
      await tester.finishSearch('e8f7', score: 'cp 900');
      await tester.letOpponentMove();
      expect(tester.warning, isNotNull);
      expect(tester.marks, BoardMarks.none);
      await tester.pressKey(LogicalKeyboardKey.home);
      expect(tester.warning, isNull);
      expect(tester.marked, isNotEmpty);
      await tester.pressKey(LogicalKeyboardKey.end);
      expect(tester.marks, BoardMarks.none);
      await tester.endGame();
    });

    testWidgets('there are none in a game without help until it is over', (tester) async {
      _store([MarkKind.mateThreat, MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startApp();
      await tester.startGame(fen: _twoRooks, hasHelp: false);
      expect(tester.marks, BoardMarks.none);
      expect(tester.boardInWords, isNot(contains('Mate threat')));
      maia.moves.add('h7h6');
      await tester.tapMoves(['h2h3']);
      await tester.letOpponentMove();
      expect(tester.movesPlayed, 2);
      expect(tester.marks, BoardMarks.none);

      // Nor after a restart.
      await tester.startApp();
      await tester.openScreen('Play');
      expect(tester.movesPlayed, 2);
      expect(tester.marks, BoardMarks.none);

      tester.play.resign();
      await tester.pumpAndSettle();
      await tester.pressKey(LogicalKeyboardKey.home);
      expect(tester.arrows, ['d2d1']);
      expect(tester.marked, contains('g1'));
    });

    testWidgets('the time can run out while the best move is looked for', (tester) async {
      _store([MarkKind.bestMove, MarkKind.pin], [MarkPlace.playing]);
      await tester.startApp();
      maia.moves.add('e8d7');
      await tester.startGame(fen: _pin, timeControl: const TimeControl(1, 0));
      await tester.tapMoves(['a2a3']);
      await tester.letOpponentMove();
      expect(engine.isSearching, isTrue);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.text('Your time is up'), findsOneWidget);
      // The position is still there to look at, with everything that belongs to it.
      expect(engine.isSearching, isTrue);
      await tester.finishSearch('d7e6');
      expect(tester.arrows, ['d7e6']);
      expect(tester.marked, {'f6'});
    });

    testWidgets('the analysis of another game goes on after the search', (tester) async {
      _store([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startApp();
      final [(:id, isNew: _)] = tester.library.add([readGame('1. e4 e5 1/2-1/2').game]);
      tester.container().read(gameAnalyserProvider.notifier).analyse([id]);
      await tester.pumpAndSettle();
      expect(engine.position, endsWith('moves e2e4 e7e5'));

      await tester.startGame();
      expect(engine.position, contains(' b '));
      await tester.finishSearch('e7e5');
      expect(tester.arrows, ['e7e5']);

      for (final (moves, best) in [
        ('moves e2e4 e7e5', 'g1f3'),
        ('moves e2e4', 'e7e5'),
        (' w KQkq - 0 1', 'e2e4'),
      ]) {
        expect(engine.position, endsWith(moves));
        await tester.finishSearch(best);
      }
      final AnalyserState(:waiting, :failed) = tester.container().read(gameAnalyserProvider);
      expect(waiting, isEmpty);
      expect(failed, isNull);
      expect(tester.library.row(id)!.isAnalysed, isTrue);
      await tester.endGame();
    });

    testWidgets('looking for it does not hold up an opponent with the same engine', (tester) async {
      _store([MarkKind.bestMove], [MarkPlace.playing]);
      await tester.startApp();
      await tester.startGame(opponent: const StockfishOpponent(3));
      expect(engine.isSearching, isTrue);
      // The user moves before anything is found.
      await tester.tapMoves(['e2e4']);
      await tester.pump(const Duration(milliseconds: 100));
      expect(engine.commands, contains('stop'));
      expect(engine.position, endsWith('moves e2e4'));
      await tester.finishSearch('e7e5');
      await tester.letOpponentMove();
      expect(tester.piecesOnBoard, startsWith('rnbqkbnr/pppp1ppp/8/4p3/4P3'));
      expect(engine.position, contains(' b '));
      await tester.finishSearch('g8f6');
      expect(tester.arrows, ['g8f6']);
      await tester.endGame();
    });

    testWidgets('there is no question about the engine, and the other marks are there', (
      tester,
    ) async {
      _store([MarkKind.bestMove, MarkKind.pin], [MarkPlace.playing]);
      await tester.startApp(downloads: FakeDownloads({Download.maia}));
      await tester.startGame(fen: _pin);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.marked, {'f6'});
      await tester.endGame();
    });

    testWidgets('an engine that breaks down does no harm', (tester) async {
      _store([MarkKind.bestMove, MarkKind.pin], [MarkPlace.playing]);
      await tester.startApp();
      await tester.startGame(fen: _pin);
      engine.die();
      await tester.pumpAndSettle();
      expect(tester.marked, {'f6'});
      expect(tester.arrows, isEmpty);
      await tester.endGame();
    });
  });

  testWidgets('a report shows them, and so does practising', (tester) async {
    _store([MarkKind.undefended, MarkKind.bestMove], [MarkPlace.analysing]);
    await tester.startApp();
    final id = tester.addOperaGame();
    await tester.openAt('${groupLocation(const OtherGames())}/game/$id');
    // Black has just taken the knight on f3.
    final report = tester.container().read(reportProvider(id).notifier)..goToMove(8);
    await tester.pumpAndSettle();
    expect(tester.marked, contains('f3'));
    await tester.finishSearch('f3d1');
    expect(tester.arrows, ['f3d1']);
    // What was better, and what was played, is still there.
    report
      ..setSide(Side.black)
      ..startPractice();
    await tester.pumpAndSettle();
    expect(tester.marks, BoardMarks.none);

    await tester
        .container()
        .read(markSettingsProvider.notifier)
        .show(MarkPlace.retrying, isOn: true);
    await tester.pumpAndSettle();
    expect(tester.marked, isNotEmpty);
  });

  testWidgets('are on no other board', (tester) async {
    // Without the engine, for which the visit has other plans.
    _store(MarkKind.values.where((it) => it != MarkKind.bestMove), MarkPlace.values);
    await tester.startApp();
    final visited = <String>{};
    final marked = <String>{};
    await onEveryScreen(tester, (name) async {
      for (final board in tester.widgetList<BoardView>(find.byType(BoardView))) {
        visited.add(name);
        if (board.marks != BoardMarks.none) marked.add(name);
      }
    });
    final others = visited.difference(marked);
    expect(
      others,
      containsAll([
        'puzzle',
        'storm',
        'streak',
        'a puzzle to decide about',
        'an opening',
        'repeat an opening',
        'trap',
        'book, start of a game',
        'book, guess',
      ]),
    );
    expect(marked, containsAll(['new game', 'report, move 17', 'practice', 'play']));
    for (final name in marked) {
      expect(name, isNot(matches('puzzle|storm|streak|trap|opening|book')));
    }
  });

  group('the settings', () {
    testWidgets('are there after a restart, and are off at first', (tester) async {
      await tester.startApp();
      await tester.openAt('/settings');
      await tester.follow('Threats and key elements');
      for (final label in ['While you play', 'On the analysis board', 'When you retry a mistake']) {
        expect(tester.isOn(label), isFalse);
      }
      await tester.turn('When you retry a mistake');
      await tester.turn('Mate threat');
      await tester.turn('Trapped piece');

      await tester.startApp();
      await tester.openAt('/settings/marks');
      expect(tester.isOn('While you play'), isFalse);
      expect(tester.isOn('On the analysis board'), isFalse);
      expect(tester.isOn('When you retry a mistake'), isTrue);
      final settings = tester.container().read(markSettingsProvider);
      expect(settings.kinds, {MarkKind.mateThreat, MarkKind.trapped});
    });

    testWidgets('are reached from more than one page, and lead back there', (tester) async {
      await tester.startApp();
      for (final page in ['/settings', '/settings/play', '/play/options']) {
        await tester.openAt(page);
        await tester.follow('Threats and key elements');
        final marks = tester.location;
        expect(marks, '$page/marks');
        await tester.follow('See an example of each');
        expect(tester.location, '$marks/threats');
        await tester.tapAndSettle(find.byType(BackButton));
        expect(tester.location, marks);
        await tester.tapAndSettle(find.byType(BackButton));
        expect(tester.location, page);
      }
    });

    testWidgets('the best move asks for the engine', (tester) async {
      final downloads = FakeDownloads();
      await tester.startApp(downloads: downloads);
      await tester.openAt('/settings/marks');
      const note = 'This needs Stockfish, which is not downloaded yet.';
      await tester.turn('Best move of the other side');
      await tester.tapAndSettle(find.text('Not now'));
      expect(find.textContaining(note), findsOneWidget);
      await tester.turn('Best move of the other side');
      expect(find.textContaining(note), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);

      await tester.turn('Best move of the other side');
      await tester.tap(find.widgetWithText(FilledButton, 'Download'));
      await tester.pump();
      downloads.finish(Download.stockfish);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining(note), findsNothing);
      expect(tester.isOn('Best move of the other side'), isTrue);
    });
  });

  group('the introduction', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    /// The squares that a text is about, such as `d4`.
    Set<String> squaresIn(String text) => {
      for (final match in RegExp(r'\b[a-h][1-8]\b').allMatches(text)) match[0]!,
    };

    for (final (page, kinds) in [
      ('threats', MarkKind.threats),
      ('key-elements', MarkKind.keyElements),
    ]) {
      testWidgets('to $page shows an example of each', (tester) async {
        await tester.startApp();
        await tester.openAt('/settings/marks/$page');
        for (final (index, kind) in kinds.indexed) {
          expect(find.text('${index + 1} of ${kinds.length}'), findsOneWidget);
          expect(find.text(kind.title(l10n)), findsOneWidget);
          expect(find.text(kind.example(l10n)), findsOneWidget);

          // What the text says is what is marked on the board.
          final MiniBoard(:marks, :fen) = tester.widget(find.byType(MiniBoard));
          expect(fen, kind.exampleFen);
          final told = squaresIn(kind.example(l10n));
          final signs = {for (final square in marks.signs.keys) square.name};
          switch (kind) {
            case MarkKind.mateThreat || MarkKind.bestMove:
              expect(told, contains(marks.moves.single.to.name));
            case MarkKind.kingInReach:
              expect(signs, {'g8'});
            case MarkKind.mobility:
              expect([
                for (final signs in marks.signs.values) signs.single.text,
              ], unorderedEquals(['8', '2']));
              expect(kind.example(l10n), allOf(contains('8 safe squares'), contains('only 2')));
            case _:
              expect(told, containsAll(signs));
              expect(signs, isNotEmpty);
          }
          expect(
            tester.getSemantics(find.byType(MiniBoard)).label,
            allOf(startsWith('Chessboard. '), contains('${kind.title(l10n)}: ')),
          );
          if (index < kinds.length - 1) await tester.tapAndSettle(find.text('Next'));
        }
        // Tapping twice does not lead further back.
        await tester.tap(find.text('Finish'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text('Finish'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(tester.location, '/settings/marks');
      });
    }

    testWidgets('can go back, and turn on what it is about', (tester) async {
      await tester.startApp();
      await tester.openAt('/settings/marks/key-elements');
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Back')).enabled, isFalse);
      await tester.tapAndSettle(find.text('Next'));
      await tester.tapAndSettle(find.text('Next'));
      await tester.tapAndSettle(find.text('Back'));
      expect(find.text('King in reach'), findsOneWidget);
      await tester.turn('Show this on the board');
      expect(tester.container().read(markSettingsProvider).at(MarkPlace.analysing), {
        MarkKind.kingInReach,
      });
      // The next one is not on because of that.
      await tester.tapAndSettle(find.text('Next'));
      expect(tester.isOn('Show this on the board'), isFalse);
    });

    test('the best move in the example is the only one that wins the queen', () {
      final position = positionFrom(MarkKind.bestMove.exampleFen);
      final after = position.copyWith(turn: Side.black).play(exampleBestMove);
      expect(after.isCheck, isTrue);
      // The king has to move, and nothing takes the knight.
      for (final MapEntry(key: from, value: targets) in after.legalMoves.entries) {
        if (targets.isEmpty) continue;
        expect(from, after.board.kingOf(Side.white));
        expect(targets.has(exampleBestMove.to), isFalse);
      }
      expect(knightAttacks(exampleBestMove.to).has(Square.d2), isTrue);
      expect(after.board.roleAt(Square.d2), Role.queen);
    });
  });
}
