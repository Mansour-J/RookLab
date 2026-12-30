import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';

import '../support/app.dart';
import '../support/exercises.dart';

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
    expect(find.textContaining('no answer'), findsWidgets);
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
    await tester.tapAndSettle(find.byTooltip('More: My openings'));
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
      await tester.tapAndSettle(find.byTooltip(RegExp('^More: ')));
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

    await tester.tapAndSettle(find.byTooltip('More: Attack'));
    await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Save as a file'));
    expect(saved.keys, ['Attack.pgn']);
    expect(readGame(saved.values.single).game.start.children.single.children, hasLength(2));

    file = 'nothing';
    await tester.openAt('/training/repertoire');
    await tester.tapAndSettle(find.text('From a PGN file'));
    expect(find.textContaining('There are no moves from the starting position'), findsOneWidget);
    expect(all(tester), hasLength(1));
  });
}
