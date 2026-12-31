import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/openings/repertoire_screen.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/training.dart';

import '../support/app.dart';
import '../support/exercises.dart';
import '../support/games.dart';

void main() {
  List<SavedRepertoire> all(WidgetTester tester) =>
      tester.container().read(savedRepertoiresProvider);

  String location(WidgetTester tester) =>
      tester.container().read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  Future<String> open(WidgetTester tester, String moves, {Side side = Side.white}) async {
    final id = tester
        .container()
        .read(savedRepertoiresProvider.notifier)
        .add('My openings', Repertoire(side, readGame(moves).game));
    await tester.openAt('/training/repertoire/$id');
    return id;
  }

  testWidgets('is made, filled, and trained', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openAt('/training');
    await tester.tapAndSettle(find.text('Your repertoire'));
    expect(find.textContaining('A repertoire is what you want to play'), findsOneWidget);
    await tester.tapAndSettle(find.text('New repertoire'));
    await tester.enterText(find.byType(TextField), 'Open games');
    await tester.tapAndSettle(find.text('Create'));

    expect(find.text('No moves yet'), findsOneWidget);
    expect(find.textContaining('You have no move here yet'), findsOneWidget);
    await tester.tapMoves(['e2e4', 'e7e5', 'g1f3']);
    await tester.tapAndSettle(find.text('Keep these 3 moves'));
    expect(find.text('Keep these 3 moves'), findsNothing);
    expect(all(tester).single.repertoire.lines.single.line, hasLength(3));

    await tester.tapAndSettle(find.text('Biggest gap'));
    expect(find.textContaining('You have no move here yet'), findsOneWidget);
    await tester.tapAndSettle(find.text('Train (2)'));
    for (final next in ['Next', 'Finish']) {
      await tester.letOtherSideMove();
      await tester.solve();
      await tester.tapAndSettle(find.text(next));
    }
    expect(find.textContaining('Train ('), findsNothing);
    await tester.tapAndSettle(find.byTooltip('Back to your repertoires'));
    expect(find.textContaining('White repertoire · '), findsOneWidget);
    await tester.tapAndSettle(find.text('Open games'));
    expect(location(tester), '/training/repertoire/${all(tester).single.id}');
  });

  testWidgets('says how well each reply is answered', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await open(tester, '1. e4 e5 2. Nf3 *');
    await tester.tapMoves(['e2e4']);
    expect(find.text('What people answer here'), findsOneWidget);
    expect(find.text('Your answer'), findsOneWidget);
    expect(find.text('no answer'), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('^e6, .*, no answer\$')), findsOneWidget);
    expect(find.textContaining('rare'), findsWidgets);
    final before = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    await tester.scrollUntilVisible(
      find.text('Once in 1000 games'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Once in 1000 games'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Once in 1000 games'));
    final id = all(tester).single.id;
    expect(tester.container().read(coverageProvider(id))!.covered, lessThan(before.value!));
  });

  testWidgets('what has no answer is in a column of its own', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (screen, textSize) in [
      (Screens.desktop, 1.0),
      (Screens.phone, 1.0),
      (Screens.smallPhone, 1.0),
      (Screens.smallPhone, 2.0),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = textSize;
      await tester.startApp(screen: screen);
      await open(tester, '1. e4 e5 (1... c5 2. Nf3) (1... a5 2. d4) 2. Nf3 *');
      await tester.tapMoves(['e2e4']);
      final list = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(find.text('Your answer'), 100, scrollable: list);
      final missing = find.text('no answer').first;
      await tester.ensureVisible(missing);
      await tester.pumpAndSettle();
      Rect cell(String text) => tester.getRect(
        find
            .descendant(
              of: find.ancestor(of: missing, matching: find.byType(InkWell)),
              matching: find.textContaining(text),
            )
            .first,
      );
      final note = tester.getRect(missing);
      expect(note.left, greaterThan(cell('e6').right));
      expect(find.textContaining('% answered'), findsWidgets);
      // The bar is beside it, or below it if the text is large. It never runs into it.
      final bar = cell('48%');
      expect(textSize == 1 ? bar.left > note.right : bar.top > note.bottom, isTrue);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a move can be taken out, and brought back', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await open(tester, '1. e4 e5 2. Nf3 *');
    await tester.tapAndSettle(find.byTooltip(RegExp('^Remove ')));
    expect(all(tester).single.repertoire.positions, isEmpty);
    await tester.tapAndSettle(find.text('Undo'));
    expect(all(tester).single.repertoire.positions, hasLength(2));
  });

  testWidgets('everything can be played from the first move', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await open(tester, '1. e4 e5 2. Nf3 *');
    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.text('Train everything from the first move'));
    expect(find.text('1 of 1'), findsOneWidget);
    await tester.solve();
    await tester.tapAndSettle(find.text('Finish'));
    // That was practice, so the two positions are still to be learnt.
    expect(find.text('Train (2)'), findsOneWidget);
  });

  testWidgets('is renamed, saved, deleted and brought back', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await open(tester, '1. e4 e5 2. Nf3 *');
    Future<void> choose(String label) async {
      await tester.tapAndSettle(find.byTooltip('More'));
      await tester.tapAndSettle(find.widgetWithText(MenuItemButton, label));
    }

    await choose('Rename');
    await tester.enterText(find.byType(TextField), 'King: pawn');
    await tester.tapAndSettle(find.text('Save'));
    expect(all(tester).single.name, 'King: pawn');

    await choose('Delete');
    expect(all(tester), isEmpty);
    expect(location(tester), '/training/repertoire');
    await tester.tapAndSettle(find.text('Undo'));
    expect(all(tester).single.name, 'King: pawn');

    await tester.openAt('/training/repertoire/gone');
    expect(find.text('This repertoire is not here any more.'), findsOneWidget);
    await tester.openAt('/training/repertoire/gone/train');
    expect(find.text('Nothing to repeat today. Well done!'), findsOneWidget);
  });

  testWidgets('comes from a file, and goes into one', (tester) async {
    final saved = <String, String>{};
    var file =
        '1. e4 e5 2. Nf3 *\n\n[White "?"]\n\n1. e4 c5 2. c3 *\n\n'
        '[FEN "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1"]\n\n1. e4 *';
    await tester.startApp(
      screen: Screens.desktop,
      overrides: [
        choosePgnFilesProvider.overrideWithValue(
          () async => [(name: 'Attack.pgn', bytes: utf8.encode(file))],
        ),
        saveFileProvider.overrideWithValue((name, bytes) async {
          saved[name] = utf8.decode(bytes);
          return true;
        }),
      ],
    );
    await tester.openAt('/training/repertoire');
    await tester.tapAndSettle(find.text('From a PGN file'));
    await tester.tapAndSettle(find.text('Create'));
    expect(all(tester).single.name, 'Attack');
    expect(all(tester).single.repertoire.lines, hasLength(2));
    expect(find.textContaining('Read 2 games. One game could not be read'), findsOneWidget);

    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Save as a file'));
    expect(saved.keys, ['Attack.pgn']);
    expect(readGame(saved.values.single).game.start.children.single.children, hasLength(2));

    file = 'nothing';
    await tester.openAt('/training/repertoire');
    await tester.tapAndSettle(find.text('From a PGN file'));
    expect(find.textContaining('There are no moves from the starting position'), findsOneWidget);
    expect(all(tester), hasLength(1));
  });

  testWidgets('takes a line from the explorer', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openAt('/training/openings');
    await tester.tapMoves(['e2e4', 'e7e5']);
    await tester.chooseFromMenu('Add to a repertoire');
    await tester.tapAndSettle(find.text('New repertoire as Black'));
    expect(all(tester).single.repertoire.side, Side.black);
    await tester.tapAndSettle(find.text('Undo'));
    expect(all(tester), isEmpty);

    await tester.chooseFromMenu('Add to a repertoire');
    await tester.tapAndSettle(find.text('New repertoire as White'));
    await tester.tapMoves(['g1f3']);
    await tester.chooseFromMenu('Add to a repertoire');
    await tester.tapAndSettle(find.text('White repertoire'));
    expect(all(tester).single.repertoire.positions, hasLength(2));
    await tester.tapAndSettle(find.text('Undo'));
    expect(all(tester).single.repertoire.positions, hasLength(1));
  });

  testWidgets('is made of the lines that the user is learning', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    tester.container().read(trainingProvider.notifier)
      ..addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'))
      ..addOpening(const OpeningLine(Side.white, 'e4 c5 c3'))
      ..addOpening(const OpeningLine(Side.black, 'd4 d5'));
    await tester.openAt('/training/repertoire');
    await tester.tapAndSettle(find.text('From the lines you are learning'));
    expect(all(tester).map((it) => (it.name, it.repertoire.lines.length)), [
      ('White repertoire', 2),
      ('Black repertoire', 1),
    ]);
    expect(find.text('From the lines you are learning'), findsNothing);
  });

  testWidgets('is made of what somebody plays', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    tester.library.add([
      for (var i = 0; i < 12; i++)
        readGame(
          '[Site "https://lichess.org/000000${10 + i}"]\n[Date "2025.12.20"]\n[White "Ada"]\n'
          '[Black "Bob"]\n[TimeControl "180"]\n\n'
          '${i < 8 ? '1. e4 e5 2. Nf3 1-0' : '1. d4 d5 0-1'}',
        ).game,
    ]);
    tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'Ada');
    await tester.openAt('/games/players/lichess/Ada/plays');
    await tester.ensureVisible(find.text('Make a repertoire of this'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Make a repertoire of this'));
    final saved = all(tester).single;
    expect(saved.name, 'White repertoire: Ada');
    expect(saved.repertoire.lines.single.line, hasLength(3));
    expect(location(tester), '/training/repertoire/${saved.id}');
  });

  testWidgets('a report says where the game left it', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    final game = tester.addOperaGame();
    tester.library.setSide(game, Side.white);
    final id = tester
        .container()
        .read(savedRepertoiresProvider.notifier)
        .add('Open games', Repertoire(Side.white, readGame('1. e4 e5 2. Nf3 d6 3. Bc4 *').game));
    await tester.openAt('/games/$game');
    final text = find.text('You left your repertoire with 3. d4. It has Bc4.');
    await tester.ensureVisible(text);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(text);
    expect(tester.container().read(reportProvider(game))!.game.moves, hasLength(5));

    tester
        .container()
        .read(savedRepertoiresProvider.notifier)
        .change(id, readGame('1. e4 e5 2. Nf3 *').game);
    await tester.pumpAndSettle();
    expect(find.text('Your repertoire has no answer to 2… d6.'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Open the repertoire'));
    expect(location(tester), '/training/repertoire/$id');
  });

  testWidgets('says when it could not be saved', (tester) async {
    await tester.startApp(
      screen: Screens.desktop,
      overrides: [
        saveFileProvider.overrideWithValue((_, _) async => throw const FileSystemException('full')),
      ],
    );
    await open(tester, '1. e4 *');
    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Save as a file'));
    expect(find.text('The file could not be saved.'), findsOneWidget);
  });

  testWidgets('for Black has a name without being given one', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openAt('/training/repertoire');
    await tester.tapAndSettle(find.text('New repertoire'));
    await tester.tapAndSettle(find.text('Cancel'));
    expect(all(tester), isEmpty);
    await tester.tapAndSettle(find.text('New repertoire'));
    await tester.tapAndSettle(find.text('As Black'));
    await tester.tapAndSettle(find.text('Create'));
    expect(all(tester).single.name, 'Black repertoire');
    expect(tester.orientation, Side.black);

    await tester.tapMoves(['e2e4', 'e7e5']);
    await tester.tapAndSettle(find.text('Keep these 2 moves'));
    await tester.tapAndSettle(find.text('Undo'));
    expect(all(tester).single.repertoire.positions, isEmpty);
    await tester.tapAndSettle(find.byTooltip('Back to your repertoires'));
    expect(find.text('Black repertoire · No moves yet'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to the training'));
    expect(location(tester), '/training');
  });

  testWidgets('leads to a move that is tapped, and back from one that is gone', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    final id = await open(tester, '1. e4 *');
    await tester.tapAndSettle(find.widgetWithText(ListTile, 'e4'));
    expect(tester.container().read(repertoireBoardProvider(id)).game.moves.single.san, 'e4');
    await tester.openAt('/training/repertoire/gone');
    await tester.tapAndSettle(find.byTooltip('Back to your repertoires'));
    expect(location(tester), '/training/repertoire');
  });
}
