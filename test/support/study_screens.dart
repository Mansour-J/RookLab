import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/keep_studies.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/study_training.dart';

import 'app.dart';
import 'exercises.dart';

/// Visits every page of the studies and calls [check] there. It begins and ends on a page with the navigation.
Future<void> onStudies(WidgetTester tester, Future<void> Function(String name) check) async {
  Future<void> go(String path) => tester.openAt('/training/studies$path');
  final container = tester.container();
  final studies = container.read(studiesProvider.notifier);
  final folders = container.read(foldersProvider.notifier);

  await go('');
  await check('studies, none');
  final folder = folders.add('Openings that I play when there is time to think about them');
  final inner = folders.add('With Black', parent: folder);
  String add(String name, String game, {CardKind? cards, String? folder, Side side = Side.white}) =>
      studies.add(
        name: name,
        game: readGame(game).game,
        side: side,
        cards: cards,
        folder: folder,
        tags: const {'a tag of some length', 'another one'},
      );
  add('The Advance Variation of the Caro-Kann Defence, with all its branches', '1. e4 c6 2. d4 d5');
  add('In a folder', '1. e4 c6', folder: inner, side: Side.black, cards: CardKind.lines);
  final opening = add('King pawn', '1. e4 e5 2. Nf3 (2. Nc3)', cards: CardKind.opening);
  final ending = add('Ending', '4k3/8/4K3/4P3/8/8/8/8 w - - 0 1', cards: CardKind.goal);
  final cards = container.read(studyCardsProvider);
  container.read(studyCardsProvider.notifier).finish(cards.of(ending).single, isSolved: true);
  await tester.pumpAndSettle();
  await check('studies');
  await tester.tapAndSettle(find.text('New'));
  await check('studies, new');
  await tester.tapAndSettle(find.text('New').first);
  await tester.tapAndSettle(find.text('Choose studies'));
  await tester.scrollUntilVisible(
    find.text('King pawn'),
    100,
    scrollable: find
        .descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable))
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('King pawn'));
  await check('studies, selected');
  await tester.tapAndSettle(find.byTooltip('Cancel'));
  await go('/folder/$folder');
  await check('studies, a folder');

  await go('/study/$opening');
  await check('study');
  final page = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
  studies.change(opening, (it) => it.copyWith(cards: () => CardKind.goal));
  await tester.pumpAndSettle();
  await tester.drag(page, const Offset(0, -500));
  await tester.pumpAndSettle();
  await check('study, a goal');
  studies.change(opening, (it) => it.copyWith(cards: () => CardKind.opening));
  await tester.pumpAndSettle();
  await tester.drag(page, const Offset(0, -3000));
  await tester.pumpAndSettle();
  await check('study, further down');
  await go('/study/$ending');
  await tester.drag(page, const Offset(0, -3000));
  await tester.pumpAndSettle();
  await check('study, its cards');

  await go('/train?studies=$opening');
  await check('study, a card');
  await tester.tapAndSettle(find.byTooltip('Stop training'));
  await go('/train?studies=$ending');
  await check('study, against the computer');
  await tester.tapMoves(['e6d6']);
  await tester.pump(const Duration(milliseconds: 100));
  engine
    ..report(18, ['cp 0 pv e8d8'])
    ..finish('e8d8');
  await tester.pumpAndSettle();
  await check('study, the goal is missed');
  await tester.tapAndSettle(find.byTooltip('Stop training'));
  final mate = add(
    'Mate',
    '[FEN "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"]\n\n1. Ra8#',
    cards: CardKind.lines,
  );
  await go('/train?studies=$mate');
  await tester.solve();
  await tester.pressButton('Finish');
  await check('study, trained');
  await tester.pressButton('Finish');

  // The book is large, and reading it takes real time.
  await tester.runAsync(() => container.read(openingBookProvider.future));
  container.read(openStudyProvider)(opening);
  await tester.pumpAndSettle();
  final board = container.read(boardControllerProvider.notifier)..toStart();
  await tester.pumpAndSettle();
  await check('study on the board, a gap');
  board.forward();
  await tester.pumpAndSettle();
  await check('study on the board, answers');
  await tester.chooseFromMenu('Work out the solution');
  await check('solution');
  await tester.tapAndSettle(find.text('Cancel'));
  board.newGame();
  await tester.pumpAndSettle();
  final keeping = container.read(askToKeepProvider)([
    (name: 'A name', game: readGame('1. e4').game, side: Side.white),
  ]);
  await tester.pumpAndSettle();
  await check('keep as a study');
  await tester.tapAndSettle(find.text('No folder'));
  await check('choose a folder');
  await tester.tapAndSettle(find.text('Cancel').last);
  await tester.tapAndSettle(find.text('Cancel'));
  await keeping;
  await go('');
}
