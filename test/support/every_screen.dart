import 'dart:async';
import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Chess, NormalMove, Side, Square;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/design/folding_line.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/reader_controller.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/openings/repertoire_screen.dart';
import 'package:rooklab/features/play/bot_manners.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/bots_setup.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/features/play/people_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_setup.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/play/player_names.dart';
import 'package:rooklab/features/play/turning.dart';
import 'package:rooklab/features/settings/board_gallery.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/features/settings/settings_part.dart';
import 'package:rooklab/features/training/storm_controller.dart';
import 'package:rooklab/features/training/streak_controller.dart';
import 'package:rooklab/library/find_games.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/opening_loader.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/storm.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:rooklab/updates/updates.dart';

import 'app.dart';
import 'books.dart';
import 'chess.dart';
import 'downloads.dart';
import 'exercises.dart';
import 'games.dart';
import 'own_puzzles.dart';
import 'post_hog.dart';
import 'puzzles.dart';
import 'sheets.dart';
import 'spaced.dart';
import 'study_screens.dart';
import 'updates.dart';
import 'web.dart';
import 'woodpecker.dart';

/// A game with everything that the move list can show.
const _annotatedPgn = r'''
[Event "Candidates' Tournament, Bled, Zagreb and Belgrade"]
[Date "1959.??.??"]
[White "A player with quite a long name"]
[Black "Another player"]
[Result "1/2-1/2"]

{A comment before the first move.} 1. e4 $18 (1. d4!? $16 {is another good move, of which much could
be said} d5 (1... Nf6 2. c4 (2. Nf3) 2... e6) 2. c4) 1... e5 {Solid} 2. Nf3 Nc6 1/2-1/2
''';

final _annotatedGame = readGame(_annotatedPgn).game;

/// What runs on a device with a screen like this. On a desktop there is more to see.
TargetPlatformVariant platformOf(Size screen) => TargetPlatformVariant.only(
  screen == Screens.desktop ? TargetPlatform.windows : TargetPlatform.android,
);

/// Visits every screen and calls [check] there.
Future<void> onEveryScreen(WidgetTester tester, Future<void> Function(String name) check) async {
  final isDesktop = defaultTargetPlatform == TargetPlatform.windows;
  Future<void> showKeyboard() => showKeyboardOn(tester);
  Future<void> hideKeyboard() => hideKeyboardOn(tester);

  Future<void> goToGames([String path = '']) async {
    tester.container().read(routerProvider).go('/games$path');
    await tester.pumpAndSettle();
  }

  final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
  await check('new game');

  await tester.tapAndSettle(find.byTooltip('More'));
  await check('menu');
  await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Load a game or position'));
  await tester.enterText(
    find.byType(TextField).last,
    '$_annotatedPgn\n\n$_annotatedPgn (2... -- 3. d4)',
  );
  await showKeyboard();
  await check('load');
  await hideKeyboard();
  await tester.tapAndSettle(find.text('Cancel'));

  if (isDesktop) {
    await tester.chooseFromMenu('Keyboard shortcuts');
    await check('keyboard shortcuts');
    await tester.tapAndSettle(find.text('Close'));
  } else {
    await tester.chooseFromMenu('Type a move');
  }
  await showKeyboard();
  await check('type a move');
  await tester.typeMove('a very long text that is not a move');
  await check('type something else');
  await hideKeyboard();
  if (!isDesktop) await tester.tapAndSettle(find.byTooltip('Close'));

  // The status with the most text.
  await tester.show(gameFrom('7k/8/6K1/8/8/8/8/5Q2 w - - 0 1', ['f1f7']));
  await check('game over');
  final main = _annotatedGame.goTo(_annotatedGame.start.children.first);
  for (final (name, game) in [
    ('annotated game', _annotatedGame),
    ('annotated game, in the main line', main),
    ('annotated game, in a variation', main.nextVariation()),
    ('annotated game, at the end', _annotatedGame.toEnd()),
  ]) {
    await tester.show(game);
    await check(name);
  }

  await tester.chooseFromMenu('Write a note');
  await check('note');
  await tester.tapAndSettle(find.text('Cancel'));
  await tester.chooseFromMenu('Draw on the board');
  await check('drawing');
  await tester.tapAndSettle(find.byTooltip('Stop drawing'));
  await onSheet(tester, check);

  tester.container().read(routerProvider).go('/board/editor');
  await tester.pumpAndSettle();
  await check('board editor');
  await tester.ensureVisible(find.text('Starting position'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Starting position'));
  await tester.ensureVisible(find.text('Empty board'));
  await tester.pumpAndSettle();
  await check('board editor, starting position');
  await tester.tapAndSettle(find.text('Empty board'));
  await check('board editor, empty');
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();

  await _playAgainstTheComputer(tester, check, clipboard);
  await _playWithoutTheComputer(tester, check);
  await _watchTwoBots(tester, check);
  await tester.openBoard();

  await tester.tapAndSettle(find.text('Engine'));
  await tester.show(gameFrom('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1'));
  await check('engine, thinking');
  const line = 'pv a1a8 e8d7 a8h8 d7e6 h1h6 e6d5 h8d8 d5c4 d8d1 c4c3 h6h3 c3c2';
  engine.report(31, ['mate 12 $line', 'cp 1520 $line', 'cp -60 $line']);
  await tester.pumpAndSettle();
  await check('engine, with lines');
  await tester.container().read(threatIsShownProvider.notifier).select(true);
  await tester.pumpAndSettle();
  engine
    ..report(14, ['cp 20 pv a8a1'])
    ..finish();
  await tester.pumpAndSettle();
  await check('threat');
  await tester.container().read(threatIsShownProvider.notifier).select(false);
  await tester.pumpAndSettle();
  engine.die();
  await tester.pumpAndSettle();
  await check('engine, broken');

  await tester.tapAndSettle(find.byTooltip('Back to where you were'));
  await tester.openAt('/training/games');
  await check('own games, at first');
  await tester.enterText(find.byType(TextField), 'nobody_with_quite_a_long_name');
  await tester.ensureVisible(find.text('Find my games'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Find my games'));
  await check('own games, a wrong name');
  await tester.openScreen('Games');
  await check('no games');
  await tester.tapAndSettle(find.text('Board'));
  await check('ways to the board');
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
  await goToGames('/other');
  await check('no other games');
  await tester.tapAndSettle(find.byTooltip('Back to Games'));
  await tester.ensureVisible(find.text('Import games'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Import games'));
  clipboard.text = '$_annotatedPgn\n\n1. e4 e4 *\n\n1. e4 e5 2. Ke3 *\n\n[White "Nobody"]\n\n*';
  await tester.ensureVisible(find.text('Paste'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Paste'));
  await check('import');
  await tester.tapAndSettle(find.text('Cancel'));

  final id = tester.addOperaGame();
  final others = tester.library.add([
    for (var i = 0; i < 9; i++)
      readGame('[White "Somebody with quite a long name $i"]\n\n1. e4 e5 1/2-1/2').game,
  ]);
  await tester.pumpAndSettle();
  await check('games');

  await tester.ensureVisible(find.text('Add a player'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Add a player'));
  await tester.enterText(find.byType(TextField), 'not/a/name');
  await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Add'));
  await showKeyboard();
  await check('add a player');
  await hideKeyboard();
  await tester.tapAndSettle(find.text('Cancel'));
  await goToGames('/players/lichess/nobody');
  await check('no such player');
  await tester.tapAndSettle(find.text('Change the name'));
  await check('change the name of a player');
  await tester.tapAndSettle(find.text('Cancel'));
  web.pages['https://lichess.org/api/games/user/somebody'] = [
    lichessGame(id: 'aaaaaaaa', white: 'somebody_with_quite_a_long_name', black: 'somebody'),
    lichessGame(id: 'bbbbbbbb', white: 'somebody', timeControl: '1/1209600', winner: 'black'),
    lichessGame(id: 'cccccccc', white: 'somebody', winner: null),
  ].join('\n');
  await goToGames('/players/lichess/somebody');
  await check('a player');
  final games = find.byKey(const PageStorageKey('games'));
  await tester.drag(games, const Offset(0, -500));
  await tester.pumpAndSettle();
  await check('games of a player');
  await tester.drag(games, const Offset(0, 1000));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.widgetWithText(OutlinedButton, 'Filter').hitTestable());
  await check('filter');
  await tester.tapAndSettle(find.text('Close'));
  await tester.filterBy('Correspondence');
  await check('a player, filtered');
  await tester.tapAndSettle(find.byTooltip('More').hitTestable());
  await check('menu of a player');
  await tester.tapAndSettle(find.text('Choose games'));
  await check('nothing chosen yet');
  await tester.scrollUntilVisible(
    find.byType(GameCard),
    100,
    scrollable: find.descendant(of: games, matching: find.byType(Scrollable)).first,
  );
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.byType(GameCard).first);
  await check('chosen games of a player');
  await _openingsAndRatings(tester, goToGames, check);
  await goToGames();
  await check('players');
  await goToGames('/other');
  await check('other games');
  tester.container().read(routerProvider).go(gameLocation(id));
  await tester.pumpAndSettle();
  await check('report');
  await tester.chooseTab('Moves');
  await check('moves of the report');
  final report = tester.container().read(reportProvider(id).notifier);
  for (final index in [17, 18, 33]) {
    report.goToMove(index);
    await tester.pumpAndSettle();
    await check('report, move $index');
  }
  report
    ..setSide(Side.black)
    ..startPractice();
  await tester.pumpAndSettle();
  await check('practice');
  await tester.pressButton('Hint');
  await check('practice, with a hint');
  await tester.pressButton('Show the answer');
  await check('practice, with the answer');
  report.stopPractice();
  await tester.pumpAndSettle();
  await tester.chooseTab('Why?');
  for (final index in [6, 17, 18, 20, 33]) {
    report.goToMove(index);
    await tester.pumpAndSettle();
    await check('why, move $index');
  }
  await tester.tapAndSettle(find.byTooltip('Back to the games'));

  Future<void> goToInsights([String path = '']) async {
    tester.container().read(routerProvider).go('/games/insights$path');
    await tester.pumpAndSettle();
  }

  await goToInsights();
  await check('insights, too few games');
  tester.addManyGames(12);
  await tester.pumpAndSettle();
  await goToGames('/other');
  await check('other games, with what they say');
  await goToInsights();
  await check('insights');
  for (final part in ['further down', 'over time', 'the numbers']) {
    await tester.drag(find.byKey(const PageStorageKey('insights')), const Offset(0, -600));
    await tester.pumpAndSettle();
    await check('insights, $part');
  }
  await goToInsights('/cause-tactic');
  await check('games of a topic');

  tester.container().read(routerProvider).go(gameLocation(others.last.id));
  await tester.pumpAndSettle();
  await check('no report');
  tester.container().read(gameAnalyserProvider.notifier).analyse([others.last.id]);
  await tester.pump(const Duration(seconds: 1));
  await check('analysing');
  engine.die();
  await tester.pumpAndSettle();
  await check('analysis failed');
  tester.container().read(routerProvider).go(gameLocation('gone'));
  await tester.pumpAndSettle();
  await check('no such game');

  await tester.openScreen('Today');
  await check('training');
  Future<void> go(String path) async {
    tester.container().read(routerProvider).go('/training/$path');
    await tester.pumpAndSettle();
    // The other side makes its first move.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  for (final path in ['progress', 'openings/repeat']) {
    await go(path);
    await check('$path, empty');
  }
  await go('puzzles');
  await check('puzzle');
  await tester.pressButton('Hint');
  await check('puzzle, with a hint');
  Finder help() => find.textContaining(RegExp(r'^(Hint|Show the move)$'));
  while (help().evaluate().isNotEmpty) {
    await tester.tapAndSettle(help());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }
  await check('puzzle, done');
  await tester.tapAndSettle(find.text('All themes'));
  await check('themes');
  await tester.tapAndSettle(find.text('Mate in 1'));

  final storm = tester.container().read(stormProvider.notifier);
  StormRun stormRun() => tester.container().read(stormProvider).run!;
  await go('storm');
  await check('storm');
  for (var i = 0; i < 6; i++) {
    await storm.attempt(stormRun().exercise.solution.move);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }
  await check('storm, some moves later');
  // Not every position has a wrong move.
  for (var isWrong = false; !isWrong;) {
    final exercise = stormRun().exercise;
    final wrong = wrongMoveIn(exercise);
    isWrong = wrong != null;
    await storm.attempt(wrong ?? exercise.solution.move);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }
  await check('storm, after a mistake');
  await tester.tapAndSettle(find.byTooltip('Stop training'));
  await check('storm, stop');
  await tester.tapAndSettle(find.widgetWithText(FilledButton, 'End the run'));
  await check('storm, over');
  await tester.scrollUntilVisible(
    find.text('Not finished'),
    200,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.pumpAndSettle();
  await check('storm, puzzles to look at');
  await tester.tapAndSettle(find.text('Not finished'));
  await check('storm, a puzzle again');

  await go('sets');
  await check('sets, empty');
  await go('sets/new');
  await check('new set');
  for (final line in ['About', 'How hard', 'How many', 'Each day']) {
    await tester.tapLine(line);
    await check('new set, $line');
  }
  await tester.tapLine('More: name, where they come from, the plan');
  await check('new set, more');
  await tester.drag(find.byType(ListView).last, const Offset(0, -5000));
  await tester.pumpAndSettle();
  await check('new set, the end of the plan');
  await go('sets/new?method=woodpecker');
  await check('new set for Woodpecker');
  await tester.tapLine('How often');
  await tester.tapLine('More: name, where they come from, the plan');
  await tester.drag(find.byType(ListView).last, const Offset(0, -5000));
  await tester.pumpAndSettle();
  await check('new set for Woodpecker, the end of the plan');
  final puzzles = [
    for (var i = 0; i < 9; i++) shortPuzzle('s$i', rating: 1000 + i),
    for (var i = 0; i < 3; i++) longPuzzle('l$i', rating: 1100 + i),
  ];
  // Long times, because those need the most room.
  List<Went> cycle(num seconds, {int misses = 3}) => [
    for (var i = 0; i < 12; i++) i < misses ? -seconds : seconds + i,
  ];
  final now = tester.container().read(clockProvider)();
  final database = tester.container().read(databaseProvider);
  addSet(database, puzzles, name: 'New', now: now);
  final open = addSet(
    database,
    puzzles,
    name: 'A set with quite a long name, as somebody might call it',
    cycles: [
      cycle(75),
      [40, -30, for (var i = 2; i < 12; i++) null],
    ],
    now: now,
  );
  final resting = addSet(
    database,
    puzzles,
    themes: {PuzzleTheme.fork},
    cycles: [for (var number = 1; number < 7; number++) cycle(700 / number, misses: 7 - number)],
    now: now,
  );
  final through = addSet(
    database,
    puzzles,
    cycles: [for (var number = 1; number < 15; number++) cycle(80 / number)],
    now: now,
  );
  tester.container().invalidate(woodpeckerProvider);
  await go('sets');
  await check('sets of Woodpecker');
  for (final (name, id) in [('open', open), ('resting', resting), ('through', through)]) {
    await go('woodpecker/$id');
    await check('woodpecker, $name');
    if (find.text('Show which ones').evaluate().isNotEmpty) {
      await tester.tapLine('Show which ones');
      await check('woodpecker, $name, not getting better yet');
    }
    for (final line in ['By theme', 'Solved at once, by cycle', 'All cycles', 'Cycle ']) {
      final label = find.descendant(
        of: find.byType(FoldingLines),
        matching: find.textContaining(line),
      );
      if (label.evaluate().isEmpty) continue;
      await tester.tapLine(tester.widget<Text>(label.first).data!);
      await check('woodpecker, $name, $line');
    }
    await tester.drag(find.byType(ListView).last, const Offset(0, -5000));
    await tester.pumpAndSettle();
    await check('woodpecker, $name, at the end');
  }
  await go('woodpecker/$open/options');
  await check('woodpecker, options');
  await go('woodpecker/$open');
  await tester.tapAndSettle(find.byTooltip('More'));
  await check('woodpecker, menu');
  await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'End this cycle'));
  await check('woodpecker, end the cycle');
  await tester.tapAndSettle(find.text('Cancel'));
  await go('woodpecker/$open/train');
  await check('woodpecker, a puzzle');
  await tester.pressButton('Hint');
  await tester.pressButton('Show the move');
  await check('woodpecker, a puzzle, missed');
  await go('woodpecker/gone');
  await check('woodpecker, no such set');

  final slips = [
    for (var i = 0; i < 4; i++) ...[knew(19 - 2 * i), missed(18 - 2 * i)],
  ];
  addSpacedSet(database, puzzles, name: 'New', now: now, id: 'fresh');
  addSpacedSet(
    database,
    puzzles,
    name: 'A set with quite a long name, as somebody might call it',
    themes: {PuzzleTheme.fork, PuzzleTheme.pin, PuzzleTheme.skewer, PuzzleTheme.hangingPiece},
    log: {
      for (var i = 0; i < 6; i++) 's$i': [knew(100), knew(95), knew(80), knew(43), missed(i)],
      's6': slips,
      's7': [...slips, (0, SpacedEvent.paused, seconds: 0)],
      'l0': [knew(9), knew(4, seconds: 700)],
    },
    plan: const SpacedPlan(slips: 4, inOneGo: 5),
    now: now,
    id: 'begun',
  );
  addSpacedSet(
    database,
    puzzles,
    log: {
      for (final puzzle in puzzles) puzzle.id: [knew(3)],
    },
    now: now,
    id: 'waiting',
  );
  tester.container().invalidate(spacedProvider);
  await go('sets');
  await check('sets of both kinds');
  for (final id in ['fresh', 'begun', 'waiting']) {
    await go('spaced/$id');
    await check('spaced repetition, $id');
    final howFar = find.textContaining(' being learned, ', findRichText: true);
    await tester.ensureVisible(howFar);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(howFar);
    await check('spaced repetition, $id, how far');
    for (final line in [
      'Leave it out, or begin again',
      'How much you remember',
      'By theme',
      'Your days with this set',
      'Left out',
    ]) {
      if (find.widgetWithText(FoldingLine, line).evaluate().isEmpty) continue;
      await tester.tapLine(line);
      await check('spaced repetition, $id, $line');
    }
    for (final part in ['in the middle', 'at the end']) {
      await tester.drag(find.byType(ListView).last, Offset(0, part == 'at the end' ? -5000 : -600));
      await tester.pumpAndSettle();
      await check('spaced repetition, $id, $part');
    }
  }
  await go('spaced/begun/options');
  await check('spaced repetition, options');
  await tester.tapLine('More: days off, the order, your time');
  for (final part in ['in the middle', 'at the end']) {
    await tester.drag(find.byType(ListView).last, Offset(0, part == 'at the end' ? -5000 : -700));
    await tester.pumpAndSettle();
    await check('spaced repetition, options, $part');
  }
  addSpacedSet(database, [shortPuzzle('x')], now: now, id: 'one');
  tester.container().invalidate(spacedProvider);
  await go('spaced/one/train');
  await check('spaced repetition, a puzzle');
  await tester.pressButton('Hint');
  await check('spaced repetition, a hint');
  await tester.pressButton('Show the move');
  await check('spaced repetition, a puzzle, missed');
  await tester.tapAndSettle(find.text('Next puzzle'));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await check('spaced repetition, once more');
  await tester.pressButton('Hint');
  await tester.pressButton('Show the move');
  await tester.tapAndSettle(find.text('Finish'));
  await check('spaced repetition, at the end');
  await go('spaced/gone');
  await check('spaced repetition, no such set');
  await go('');
  await check('training, with sets');

  final streak = tester.container().read(streakProvider.notifier);
  await go('streak');
  await check('streak');
  streak.skip();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await check('streak, after skipping');
  for (var isWrong = false; !isWrong;) {
    final exercise = tester.container().read(streakProvider).run!.exercise;
    final wrong = wrongMoveIn(exercise);
    isWrong = wrong != null;
    streak.attempt(wrong ?? exercise.solution.move);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }
  await check('streak, a mistake');
  await tester.tapAndSettle(find.text('See the result'));
  await check('streak, over');
  await go('');
  await check('training, with runs');

  await go('games');
  await check('own games');
  await go('games/mistakes');
  await check('mistakes');
  await go('today');
  await check('all that is due today');
  await _ownPuzzles(tester, go, check);
  await go('openings');
  await check('openings');
  tester.container().read(explorerProvider.notifier).open(Opening.gameOf('e4 e5 Nf3 Nc6 Bb5'));
  await tester.pumpAndSettle();
  await tester.chooseFromMenu('Learn it as White');
  await check('an opening');
  await tester.tapAndSettle(find.byTooltip('Search for an opening'));
  await showKeyboard();
  await check('search for an opening');
  await hideKeyboard();
  await tester.tapAndSettle(find.byTooltip('Close').last);
  await go('openings/repeat');
  await check('repeat an opening');
  await go('repertoire');
  await check('no repertoires');
  await tester.tapAndSettle(find.text('New repertoire'));
  await check('new repertoire');
  await tester.tapAndSettle(find.text('Cancel'));
  final repertoire = tester
      .container()
      .read(savedRepertoiresProvider.notifier)
      .add(
        'What I play against the king pawn when there is time to think',
        Repertoire(Side.black, readGame('1. e4 e5 (1... c5) 2. Nf3 Nc6 *').game),
      );
  await tester.pumpAndSettle();
  await check('repertoires');
  await go('repertoire/$repertoire');
  await check('repertoire');
  tester.container().read(repertoireBoardProvider(repertoire).notifier).open(Opening.gameOf('e4'));
  await tester.pumpAndSettle();
  await check('answers in a repertoire');
  tester
      .container()
      .read(repertoireBoardProvider(repertoire).notifier)
      .open(Opening.gameOf('e4 e5 Bc4 Nf6'));
  await tester.pumpAndSettle();
  await check('moves to keep');
  await go('repertoire/$repertoire/train');
  await check('repertoire training');
  await go('traps');
  await check('traps');
  await go('traps/acceptedGambit');
  await check('trap');
  await onStudies(tester, check);
  await go('progress');
  await check('progress');
  await go('progress/themes');
  await check('all themes');

  await _books(tester, check);

  await tester.openScreen('Settings');
  await check('settings');
  for (final part in SettingsPart.values) {
    await tester.openAt(part.location);
    await check('settings, ${part.name}');
  }
  await tester.openAt(EngineOptions.path);
  await check('settings, engine');
  await tester.drag(find.byType(Scrollable).last, const Offset(0, -700));
  await tester.pumpAndSettle();
  await check('settings, engine, further down');
  await tester.openFeedback();
  await showKeyboard();
  await check('feedback');
  await tester.enterText(find.byType(TextField).first, 'A message that nobody gets. ' * 9);
  await tester.enterText(find.byType(TextField).last, 'nobody');
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Send'));
  await check('feedback, no address');
  await tester.enterText(find.byType(TextField).last, 'somebody_with_a_long_name@example.org');
  await tester.pumpAndSettle();
  web.problem = OnlineProblem.siteFailed;
  await tester.tapAndSettle(find.text('Send'));
  await check('feedback, not sent');
  web.problem = null;
  await hideKeyboard();
  await tester.tapAndSettle(find.text('Cancel'));
  await tester.openAt(BoardGallery.path);
  await check('boards');
  await tester.openAt(BoardGallery.piecesPath);
  await check('pieces');
  await _marks(tester, check);
}

Future<void> _openingsAndRatings(
  WidgetTester tester,
  Future<void> Function([String path]) go,
  Future<void> Function(String name) check,
) async {
  final container = tester.container();
  const player = GamesOfPlayer(GameSite.lichess, 'somebody');
  await go('/players/lichess/somebody/plays');
  await check('openings of a player, without games');
  final loader = container.read(openingLoaderProvider(player).notifier);
  await loader.load();
  await tester.pumpAndSettle();
  await check('openings of a player');
  await tester.drag(find.byType(ListView).last, const Offset(0, -300));
  await tester.pumpAndSettle();
  await check('openings of a player, further down');
  await tester.drag(find.byType(ListView).last, const Offset(0, -1500));
  await tester.pumpAndSettle();
  await check('openings of a player, more games');
  web.problem = OnlineProblem.tooManyRequests;
  await loader.load();
  await tester.pumpAndSettle();
  await tester.drag(find.byType(ListView).last, const Offset(0, -1500));
  await tester.pumpAndSettle();
  await check('openings of a player, not loaded');
  container.read(findGamesProvider)(Chess.initial, group: player);
  await tester.pumpAndSettle();
  await check('games with a position');
  await tester.tapAndSettle(find.byTooltip('Close').last);
  container.read(findGamesProvider)(Opening.gameOf('h4 h5 a4').position);
  await tester.pumpAndSettle();
  await check('no games with a position');
  await tester.tapAndSettle(find.byTooltip('Close').last);

  await go('/players/lichess/somebody/ratings');
  await check('ratings, from games');
  web.problem = null;
  web.pages['https://lichess.org/api/user/longname/rating-history'] = jsonEncode([
    {
      'name': 'Blitz',
      'points': [
        [2024, 0, 31, 1500],
        [2024, 5, 1, 1620],
        [2026, 11, 1, 1580],
      ],
    },
    {
      'name': 'Correspondence',
      'points': [
        [2025, 1, 1, 1500],
      ],
    },
  ]);
  await go('/players/lichess/longname/ratings');
  await check('ratings');

  container.read(playersProvider.notifier).see(GameSite.chessCom, 'another_quite_long_name_there');
  await go('/players/lichess/somebody');
  await tester.tapAndSettle(find.byTooltip('More').hitTestable());
  await tester.tapAndSettle(find.text('Add another account'));
  await check('add another account');
  await tester.scrollUntilVisible(
    find.widgetWithText(ListTile, 'another_quite_long_name_there'),
    50,
    scrollable: find.descendant(of: find.byType(AlertDialog), matching: find.byType(Scrollable)),
  );
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.widgetWithText(ListTile, 'another_quite_long_name_there'));
  await check('a player with two accounts');
  final person = container.read(accountsOfPeopleProvider).keys.single;
  await go('/people/${person.id}/ratings');
  await check('ratings of two accounts');
  await go('/people/${person.id}/plays');
  // The message that a site did not answer goes after a while.
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
  await tester.drag(find.byType(ListView).last, const Offset(0, -1500));
  await tester.pumpAndSettle();
  await check('openings of two accounts');
  await go('/insights/plays');
  await check('your openings');
  await go('/insights/ratings');
  await check('your ratings');
  await tester.openAt('/training/games');
  await check('own games, with an account');
  await go();
  await check('players, with two accounts');
  await go('/people/${person.id}');
  await tester.tapAndSettle(find.byTooltip('More').hitTestable());
  await tester.tapAndSettle(find.text('Separate the accounts'));
}

/// The sheet with exercises, and what can be chosen about it.
Future<void> onSheet(WidgetTester tester, Future<void> Function(String name) check) async {
  tester.container().read(openSheetProvider)([
    for (var i = 0; i < 7; i++) entryOf(i.isEven ? mateInOne : backRank),
  ], title: 'Tactics for Tuesday');
  await tester.pumpAndSettle();
  await check('sheet with exercises');
  await tester.ensureVisible(find.text('US Letter'));
  await tester.pumpAndSettle();
  await check('sheet with exercises, further down');
  await tester.tapAndSettle(find.byTooltip('Close'));
}

Future<void> _marks(WidgetTester tester, Future<void> Function(String name) check) async {
  final settings = tester.container().read(markSettingsProvider.notifier);
  await tester.openAt('/settings/board/marks');
  await check('marks');
  await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
  await tester.pumpAndSettle();
  await check('marks, further down');
  for (final (page, kinds) in [
    ('threats', MarkKind.threats),
    ('key-elements', MarkKind.keyElements),
  ]) {
    await tester.openAt('/settings/board/marks/$page');
    for (final kind in kinds) {
      await check('marks, an example of ${kind.name}');
      await tester.tapAndSettle(find.byType(FilledButton));
    }
  }
  final before = tester.container().read(markSettingsProvider).kinds;
  for (final kind in MarkKind.values) {
    await settings.turnOnAt(MarkPlace.analysing, kind);
  }
  await tester.openBoard();
  await tester.show(gameFrom('r2qr1k1/p4ppp/2n2n2/2pp2B1/1b2n3/2NP1N2/PPP1QPPP/R4K1R b - - 0 1'));
  await check('marks on the board');
  engine
    ..report(14, ['cp 20 pv d3e4'])
    ..finish();
  await tester.pumpAndSettle();
  await check('marks on the board, with an arrow');
  for (final kind in MarkKind.values) {
    await settings.turn(kind, isOn: before.contains(kind));
  }
  await tester.openAt('/settings');
}

Future<void> _books(WidgetTester tester, Future<void> Function(String name) check) async {
  await tester.openScreen('Books');
  await check('no books');
  final container = tester.container();
  final shelf = container.read(bookShelfProvider.notifier);
  final id = await shelf.add((
    name: 'A_book_with_quite_a_long_name.pgn',
    bytes: utf8.encode(bookPgn),
  ));
  await tester.pumpAndSettle();
  await check('books, a new one');
  await tester.tapAndSettle(find.byIcon(Icons.more_vert));
  await check('books, menu');
  await tester.tapAndSettle(find.text('Rename'));
  await showKeyboardOn(tester);
  await check('books, rename');
  await hideKeyboardOn(tester);
  await tester.tapAndSettle(find.text('Cancel'));
  await tester.tapAndSettle(find.byIcon(Icons.more_vert));
  await tester.tapAndSettle(find.text('Remove'));
  await check('books, remove');
  await tester.tapAndSettle(find.text('Cancel'));

  Future<void> go(String path) async {
    container.read(routerProvider).go('/books/$id$path');
    await tester.pumpAndSettle();
  }

  await go('');
  await check('contents of a book');
  await go('/1');
  await check('book, start of a game');
  final controller = container.read(readerProvider((book: id!, number: 1)).notifier);
  controller.forward();
  await tester.pumpAndSettle();
  await check('book, with variations');
  controller.toEnd();
  await tester.pumpAndSettle();
  await check('book, end of a game');
  await tester.tapAndSettle(find.byTooltip('More'));
  await check('book, menu');
  await tester.tapAndSettle(find.text('Reading settings'));
  await check('book, settings');
  await tester.tapAndSettle(find.text('Close'));
  controller.guess();
  await tester.pumpAndSettle();
  await check('book, guess');
  controller.playMove(const NormalMove(from: Square.a2, to: Square.a3));
  await tester.pumpAndSettle();
  await check('book, wrong guess');
  controller.stopGuessing();
  for (final (number, name) in [(2, 'only text'), (3, 'a position'), (4, 'a problem')]) {
    await go('/$number');
    await check('book, $name');
  }
  await go('');
  await check('contents of a book, partly read');
  await tester.openScreen('Books');
  await check('books, partly read');
  await go('gone');
  await check('no such book');
  await go('/99');
  await check('no such game in a book');
  // The place is saved a moment later.
  await tester.pump(const Duration(seconds: 1));
}

/// The keyboard of a phone or tablet takes some of the room.
Future<void> showKeyboardOn(WidgetTester tester) async {
  if (defaultTargetPlatform == TargetPlatform.windows) return;
  tester.view.viewInsets = const FakeViewPadding(bottom: 500);
  await tester.pumpAndSettle();
}

Future<void> hideKeyboardOn(WidgetTester tester) async {
  tester.view.resetViewInsets();
  await tester.pumpAndSettle();
}

Future<void> _ownPuzzles(
  WidgetTester tester,
  Future<void> Function(String path) go,
  Future<void> Function(String name) check,
) async {
  final container = tester.container();
  container.read(playersProvider.notifier).see(GameSite.lichess, 'somebody_with_quite_a_long_name');
  final [mine, theirs] = tester.library.add([
    missedMateGame(black: 'Somebody with quite a long name', date: '2025.12.20'),
    missedMateGame(white: 'somebody_with_quite_a_long_name', link: 'https://lichess.org/dddddddd'),
  ]);
  tester.library
    ..setSide(mine.id, Side.white)
    ..setAnalysis(mine.id, missedMateGame(), missedMateAnalysis())
    ..setAnalysis(theirs.id, missedMateGame(), missedMateAnalysis());
  await go('games/own');
  await check('players with puzzles, not searched');
  await go('games/own/other');
  await check('puzzles of a player, not searched');

  container.read(puzzleFinderProvider.notifier).start();
  await tester.pumpAndSettle();
  await check('puzzles of a player, searching');
  container.read(puzzleFinderProvider.notifier).stop();
  OwnPuzzleTable(database).setFound(mine.id, 'white', [
    for (var i = 0; i < 9; i++) ownPuzzle('$i', quality: 90.0 - i),
  ], now: DateTime(2026));
  final puzzles = container.read(ownPuzzlesProvider.notifier)..refresh();
  final all = container.read(ownPuzzlesProvider);
  for (final puzzle in all.take(4)) {
    puzzles.decide(puzzle, PuzzleStatus.published);
  }
  puzzles.decide(all.last, PuzzleStatus.blocked);
  container.read(trainingProvider.notifier)
    ..finishOwnPuzzle('0', isSolved: true)
    ..finishOwnPuzzle('1', isSolved: false);
  await go('games/own');
  await check('players with puzzles');
  for (final lane in ['training', 'leftOut']) {
    await go('games/own/other?show=$lane');
    await check('puzzles of a player, $lane');
  }
  await go('games/own/other/puzzle?id=5');
  await check('a puzzle from a game');
  await tester.pressButton('Hint');
  await tester.pressButton('Show the move');
  await check('a puzzle from a game, done');
  // With large text, the button is further down.
  await tester.scrollUntilVisible(
    find.text('Leave out'),
    50,
    scrollable: find
        .descendant(of: find.byType(ExerciseView), matching: find.byType(Scrollable))
        .last,
  );
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Leave out'));
  await check('the next puzzle');
  await go('games/own/other/puzzle?show=leftOut&id=8');
  await check('a puzzle that is left out');
  await go('games/own/other/puzzle?id=gone');
  await check('no such puzzle');
}

Future<void> _playAgainstTheComputer(
  WidgetTester tester,
  Future<void> Function(String name) check,
  FakeClipboard clipboard,
) async {
  await tester.openScreen('Play');
  await check('choose an opponent');
  await tester.tapAndSettle(find.text('Bots'));
  await check('choose a bot');
  await tester.ensureVisible(find.text('Sargon'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Sargon'));
  await check('choose an old program');
  await tester.ensureVisible(find.text('Stockfish'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Stockfish'));
  await check('choose a level');
  await tester.drag(find.byType(Scrollable).last, const Offset(0, -500));
  await tester.pumpAndSettle();
  await check('choose a clock');
  // Large text leaves room for little of it at a time.
  Future<void> open(String label) async {
    await tester.scrollUntilVisible(
      find.text(label),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text(label));
  }

  await open('Other clock');
  await check('choose another clock');
  await tester.tapAndSettle(find.text('Cancel'));
  await open('Paste a position (FEN) or a game (PGN)');
  await check('paste a start');
  // This game is over.
  clipboard.text = '1. f3 e5 2. g4 Qh4#';
  await tester.ensureVisible(find.text('Paste'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Paste'));
  await check('paste a start, with a problem');
  await tester.tapAndSettle(find.text('Cancel'));
  final container = tester.container();
  await container.read(withoutHelpProvider.notifier).select(true);
  await tester.pumpAndSettle();
  await check('choose a game without help');
  await container.read(withoutHelpProvider.notifier).select(false);
  await tester.openAt('/play/options');
  // Some of the switches are only there while another one is on.
  await container.read(playEvaluationBarProvider.notifier).select(true);
  await tester.pumpAndSettle();
  await check('while you play');
  await container.read(playEvaluationBarProvider.notifier).select(false);
  await tester.openScreen('Play');

  final play = tester.container().read(playProvider.notifier)
    ..start(
      const GameSetup(
        opponent: MaiaOpponent(1500),
        side: Side.white,
        timeControl: TimeControl(15, 10),
      ),
      userName: 'You',
    );
  await tester.pumpAndSettle();
  await check('play');
  engine
    ..report(14, ['cp 30 pv e2e4 e7e5'])
    ..finish();
  await tester.pumpAndSettle();
  maia.moves.addAll(['e7e5', 'd8h4']);
  await tester.tapMoves(['f2f3']);
  await check('play, the opponent is thinking');
  engine
    ..report(14, ['cp 250 pv e7e5'])
    ..finish('e7e5');
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await check('play, paused at a blunder');
  await tester.tapAndSettle(find.byTooltip('Show the best move'));
  await check('play, the best move');
  await tester.tapAndSettle(find.byTooltip('Play on'));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await check('play, a comment');
  engine
    ..report(14, ['cp -30 pv g1h3'])
    ..finish('g1h3');
  final more = [
    explainMovesProvider,
    judgeOpponentProvider,
    playEvaluationBarProvider,
    playEvaluationNumberProvider,
  ];
  for (final setting in more) {
    await container.read(setting.notifier).select(true);
  }
  await tester.pumpAndSettle();
  await check('play, all that can be said');
  for (final setting in more) {
    await container.read(setting.notifier).select(false);
  }
  await tester.pumpAndSettle();
  for (final step in ['piece', 'move']) {
    await tester.tapAndSettle(find.byTooltip('Hint'));
    await check('play, a hint for the $step');
  }
  await tester.tapAndSettle(find.byTooltip('Back'));
  await check('play, an earlier position');
  await tester.tapAndSettle(find.byTooltip('Back'));
  await check('play, an earlier position of the user');
  await tester.tapMoves(['f2f4']);
  await check('play, go on from there');
  await tester.tapAndSettle(find.text('Cancel'));
  if (find.widgetWithText(Tab, 'Moves').evaluate().isNotEmpty) {
    await tester.chooseTab('Moves');
    await check('play, the moves');
    await tester.chooseTab('Game');
  }
  await tester.tapAndSettle(find.byTooltip('More'));
  await check('play, menu');
  await tester.tapAndSettle(find.text('New game'));
  await check('play, another game');
  await tester.tapAndSettle(find.text('Keep playing'));
  await tester.tapAndSettle(find.byTooltip('More'));
  await tester.tapAndSettle(find.text('Resign'));
  await check('play, resign');
  await tester.tapAndSettle(find.text('Keep playing'));
  await tester.chooseFromMenu('Offer a draw');
  await check('play, offer a draw');
  await tester.tapAndSettle(find.text('Keep playing'));
  for (final talk in [DrawTalk.offered, DrawTalk.standsBetter]) {
    play.state = play.state!.withHint(null).withDraw(talk);
    await tester.pumpAndSettle();
    await check('play, a draw: ${talk.name}');
  }
  tester.container().read(playFromProvider)(play.state!.game.toStart().position, Side.white);
  await tester.pumpAndSettle();
  await check('play from a position instead');
  tester.container().read(playStartProvider.notifier).clear();
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Back to the game'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Back to the game'));
  await tester.container().read(premovesProvider.notifier).select(true);
  await tester.tapMoves(['g2g4', 'g1f3']);
  await check('play, a planned move');
  engine
    ..report(14, ['mate 1 pv d8h4'])
    ..finish('d8h4');
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.byTooltip('Play on'));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await check('play, over');
  tester.container().read(playFromProvider)(play.state!.game.toStart().position, Side.black);
  await tester.pumpAndSettle();
  await check('play from a position');
  tester.container().read(playStartProvider.notifier).clear();
  tester.library.delete(tester.library.state.single.id);
  play.start(
    const GameSetup(
      opponent: MaiaOpponent(1500),
      side: Side.white,
      timeControl: null,
      hasHelp: false,
    ),
    userName: 'You',
  );
  await tester.pumpAndSettle();
  await check('play, without help');
  await tester.tapAndSettle(find.byTooltip('Without help'));
  await check('play, why there is no help');
  await tester.tapAndSettle(find.text('Close'));
  play.close();
  await tester.pumpAndSettle();
  await open('No finished games yet');
  await check('records');
  await tester.tapAndSettle(find.text('Reset all records'));
  await check('reset all records');
  await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Reset all records'));
}

/// Two people who share the device. One has a long name, and the other has none.
Future<void> _playWithoutTheComputer(
  WidgetTester tester,
  Future<void> Function(String name) check,
) async {
  final container = tester.container();
  Future<void> turn(Turning turning) async {
    await container.read(turningProvider.notifier).select(turning);
    await tester.pumpAndSettle();
  }

  // The page is still where the records are.
  final people = find.text('Two players');
  await tester.scrollUntilVisible(people, -300, scrollable: _choicesOf<PlaySetup>());
  await tester.pumpAndSettle();
  await tester.tapAndSettle(people);
  await check('two people get ready');
  await container
      .read(playerNameProviders[Side.black]!.notifier)
      .select('Wolfeschlegelsteinhausenbergerdorff');
  await container.read(timeControlProvider.notifier).select(const TimeControl(15, 10));
  await turn(Turning.pieces);
  await check('two people get ready, with a name');
  await tester.scrollUntilVisible(
    find.text('What turns after a move'),
    200,
    scrollable: _choicesOf<PeopleSetup>(),
  );
  await tester.pumpAndSettle();
  await check('two people choose what turns');
  await tester.scrollUntilVisible(
    find.text('Play from a position'),
    200,
    scrollable: _choicesOf<PeopleSetup>(),
  );
  await tester.pumpAndSettle();
  await check('two people can paste a start');
  await tester.tapAndSettle(startGameButton);
  await tester.tapMoves(['e2e4', 'd7d5', 'e4d5']);
  await check('play, the pieces are turned');
  await turn(Turning.board);
  await check('play, the board is turned');
  await tester.tapAndSettle(find.byTooltip('More'));
  await check('play, menu for two people');
  await tester.ensureVisible(find.text('Agree on a draw'));
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Agree on a draw'));
  await check('play, a draw for both');
  await tester.tapAndSettle(find.text('Keep playing'));
  await tester.chooseFromMenu('Resign');
  await check('play, who resigns');
  await tester.tapAndSettle(find.text('Keep playing'));
  await tester.tapMoves([for (var i = 0; i < 2; i++) ...knightsBackAndOut]);
  await check('play, a draw to claim');
  container.read(playProvider.notifier).resign(Side.black);
  await tester.pumpAndSettle();
  await check('play, one of two people resigned');
  container.read(playFromProvider)(positionFrom('7k/8/8/8/8/8/P7/K7 b - - 0 1'), Side.white);
  await container.read(pairingProvider.notifier).select(Pairing.people);
  await tester.pumpAndSettle();
  await check('two people play from a position');
  container.read(playStartProvider.notifier).clear();
  await turn(Turning.nothing);
  await container.read(timeControlProvider.notifier).select(null);
  tester.library.delete(tester.library.state.single.id);
  container.read(playProvider.notifier).close();
  await tester.pumpAndSettle();
}

/// What scrolls on a page before a game. The navigation can scroll too.
Finder _choicesOf<T>() =>
    find.descendant(of: find.byType(T), matching: find.byType(Scrollable)).first;

/// Two bots, while the user watches.
Future<void> _watchTwoBots(WidgetTester tester, Future<void> Function(String name) check) async {
  final play = tester.container().read(playProvider.notifier);
  Future<void> watch(int moves) async {
    for (var i = 0; i < moves; i++) {
      await tester.pump(MatchSpeed.normal.shortestMove);
      await tester.pumpAndSettle();
    }
  }

  await tester.tapAndSettle(find.text('Two bots'));
  await check('two bots get ready');
  final bar = find.text('Evaluation bar');
  await tester.scrollUntilVisible(bar, 300, scrollable: _choicesOf<BotsSetup>());
  await tester.pumpAndSettle();
  await tester.tapAndSettle(bar);
  await check('two bots get a speed and a bar');
  final start = tester.container().read(playStartProvider.notifier)
    ..select(Chess960.start(0), Side.white);
  await tester.pumpAndSettle();
  await check('two bots get a start that not both of them know');
  start.clear();
  await tester.pumpAndSettle();
  await tester.tapAndSettle(startGameButton);
  await check('play, two bots');
  await tester.tapAndSettle(find.byTooltip('Pause'));
  engine
    ..report(14, ['cp 130 pv e2e4'])
    ..finish();
  await tester.pumpAndSettle();
  await check('play, two bots pause');
  await tester.tapAndSettle(find.byTooltip('More'));
  await check('play, menu for two bots');
  await tester.pressKey(LogicalKeyboardKey.escape);
  maia.isBroken = true;
  await tester.tapAndSettle(find.byTooltip('Next move'));
  expect(tester.takeException(), isStateError);
  await check('play, a bot stopped working');
  maia.isBroken = false;
  await tester.container().read(matchBarProvider.notifier).select(false);
  play.close();
  await tester.pumpAndSettle();
  play.start(
    const GameSetup.between(
      white: CharacterOpponent(Character.comet, 1100),
      black: MaiaOpponent(1100),
      timeControl: null,
    ),
    userName: 'You',
  );
  maia.moves.addAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
  await tester.pumpAndSettle();
  await watch(4);
  await check('play, a bot won');
  for (final game in tester.library.state) {
    tester.library.delete(game.id);
  }
  play.close();
  await tester.container().read(pairingProvider.notifier).select(Pairing.computer);
  await tester.pumpAndSettle();
}

/// Visits what the app shows about downloads. Needs an app that was started with [downloads].
Future<void> onEveryDownload(
  WidgetTester tester,
  FakeDownloads downloads,
  Future<void> Function(String name) check,
) async {
  final container = tester.container();
  final controller = container.read(downloadsProvider.notifier);
  Finder button(String text) =>
      find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

  await container.read(engineIsOnProvider.notifier).select(true);
  await tester.pumpAndSettle();
  await check('download, asking');
  await tester.tapAndSettle(button('Download'));
  downloads.receive(Download.stockfish, FakeDownloads.size ~/ 3);
  await tester.pumpAndSettle();
  await check('download, on its way');
  downloads.fail(Download.stockfish, DownloadProblem.notConnected);
  await tester.pumpAndSettle();
  await check('download, failed');
  await tester.tapAndSettle(button('Not now'));
  await check('download, refused');

  await tester.openScreen('Play');
  final start = startGameButton;
  await tester.ensureVisible(start);
  await tester.tapAndSettle(start);
  await check('download, two');
  await tester.tapAndSettle(button('Not now'));
  await tester.openAt('/play/options');
  await check('download, while you play');

  await tester.openAt(SettingsPart.downloads.location);
  controller.start(Download.maia);
  downloads.finish(Download.maia);
  controller.start(Download.stockfish);
  downloads.receive(Download.stockfish, FakeDownloads.size ~/ 3);
  await tester.pumpAndSettle();
  await check('download, settings');
}

/// Visits what the app shows about new versions. Needs an app that was started with [installer], and with
/// the overrides of [site].
Future<void> onEveryUpdate(
  WidgetTester tester,
  FakeInstaller installer,
  FakeSite site,
  Future<void> Function(String name) check,
) async {
  final updates = tester.container().read(updatesProvider.notifier);
  // The end of a stream does not wait for the clock of the test.
  Future<void> letStreamsEnd() async {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }

  Future<void> show(String name) async {
    await letStreamsEnd();
    // Some of the bars never stop moving.
    await tester.pump(const Duration(milliseconds: 500));
    await check('update, $name');
  }

  await tester.openAt(SettingsPart.updates.location);
  await show('not checked');
  web.pages.addAll(releasePages('1.0.0'));
  await updates.check('1.0.0');
  await show('none');
  web.problem = OnlineProblem.notConnected;
  await updates.check('1.0.0');
  await show('not connected');
  web
    ..problem = null
    ..pages.clear()
    ..pages.addAll(releasePages('10.20.30', bytes: 30 << 20, notes: releaseNotes * 5));
  for (final reason in ByHand.values) {
    installer.byHand = reason;
    await updates.check('1.0.0');
    await show('by hand, ${reason.name}');
  }
  installer.byHand = null;
  await updates.check('1.0.0');
  await show('available');
  await tester.tapAndSettle(find.text('Show everything'));
  await show('available, with everything that is new');
  updates.update();
  await tester.pump();
  site.arriving.add(List.filled(10 << 20, 0));
  await show('arriving');
  unawaited(site.arriving.close());
  await show('only a part has arrived');

  web.pages
    ..clear()
    ..addAll(releasePages('10.20.30'));
  installer.preparing = Completer();
  await updates.check('1.0.0');
  updates.update();
  await tester.pump();
  site.arriving.add([1, 2, 3]);
  unawaited(site.arriving.close());
  await show('preparing');
  installer.preparing.complete();
  await show('installing');
  installer.installing.complete(false);
  await show('ready, but not wanted');
  for (final problem in UpdateProblem.values) {
    installer.installing = Completer();
    unawaited(updates.install());
    await tester.pump();
    installer.installing.completeError(UpdateException(problem));
    await show('failed, ${problem.name}');
  }
}

/// Starts the app when there is a new version, and visits what leads to it.
Future<void> onUpdatePrompt(
  WidgetTester tester,
  Size screen,
  Future<void> Function(String name) check,
) async {
  await tester.startApp(
    screen: screen,
    onBoard: false,
    updateInstaller: FakeInstaller(),
    internet: FakeWeb()..pages.addAll(releasePages('10.20.30', notes: releaseNotes * 5)),
  );
  expect(find.text('Update to the Latest Version to Continue'), findsOneWidget);
  await check('there is a new version');
}

/// Starts the app when it can count what is used, and visits the settings for that.
Future<void> onStatistics(
  WidgetTester tester,
  Size screen,
  Future<void> Function(String name) check,
) async {
  await tester.startApp(screen: screen, onBoard: false, postHog: FakePostHog());
  await tester.openAt(SettingsPart.statistics.location);
  await check('statistics, on');
  await tester.tapAndSettle(find.text('Count what I use'));
  await check('statistics, off');
}
