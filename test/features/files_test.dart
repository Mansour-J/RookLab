import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/features/settings/theme_mode.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/files.dart';

import '../support/app.dart';

void main() {
  final list = find
      .descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable))
      .first;
  late Map<String, Uint8List> saved;
  Uint8List? chosen;
  Object? failure;

  setUp(() {
    saved = {};
    chosen = null;
    failure = null;
  });

  Future<void> start(WidgetTester tester) => tester.startApp(
    screen: Screens.desktop,
    overrides: [
      saveFileProvider.overrideWithValue((name, bytes) async {
        if (failure case final failure?) throw failure;
        saved[name] = bytes;
        return true;
      }),
      openFileProvider.overrideWithValue(() async => chosen),
    ],
  );

  String addGame(WidgetTester tester) {
    final library = tester.container().read(gameLibraryProvider.notifier);
    final game = readGame(
      '[White "Anna / B."]\n[Black "Carl"]\n[Date "2026.12.??"]\n\n'
      '1. e4 { [%clk 0:05:00] Mine } e5 *',
    ).game;
    final id = library.add([game]).single.id;
    library.setAnalysis(
      id,
      game,
      const GameAnalysis(
        limit: EngineLimit(depth: 16),
        positions: [
          AnalysedPosition(PawnScore(20)),
          AnalysedPosition(PawnScore(35)),
          AnalysedPosition(PawnScore(-41)),
        ],
      ),
    );
    return id;
  }

  testWidgets('a game is saved with its analysis', (tester) async {
    await start(tester);
    final id = addGame(tester);
    tester.container().read(routerProvider).go('/games/$id');
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.text('Save as a file'));
    expect(find.text('Game saved'), findsOneWidget);
    expect(saved.keys.single, 'Anna _ B_ - Carl.pgn');
    final pgn = utf8.decode(saved.values.single);
    expect(pgn, contains('[%eval 0.35,16]'));
    expect(pgn, contains('[%eval -0.41,16]'));
    expect(pgn, contains('[%clk 0:05:00]'));
    expect(readGame(pgn).game.start.children.single.note, 'Mine');

    failure = StateError('The disk is full');
    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.text('Save as a file'));
    expect(tester.takeException(), isStateError);
    expect(find.text('The file could not be saved.'), findsOneWidget);
    // The game itself did not change.
    final stored = tester.container().read(gameLibraryProvider.notifier).pgnOf(id);
    expect(stored, isNot(contains('eval')));
  });

  testWidgets('a backup is saved, and restored on another device', (tester) async {
    await start(tester);
    addGame(tester);
    await tester.openAt('/settings/backup');
    await tester.container().read(themeModeProvider.notifier).select(ThemeMode.dark);
    await tester.scrollUntilVisible(find.text('Save a backup'), 200, scrollable: list);
    await tester.ensureVisible(find.text('Save a backup'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Save a backup'));
    expect(find.text('Backup saved'), findsOneWidget);
    expect(saved.keys.single, matches(r'^RookLab \d{4}-\d\d-\d\d\.rooklab$'));

    database.execute('DELETE FROM games');
    await tester.container().read(themeModeProvider.notifier).select(ThemeMode.light);
    await start(tester);
    expect(tester.container().read(gameLibraryProvider), isEmpty);
    await tester.openAt('/settings/backup');
    await tester.scrollUntilVisible(find.text('Restore a backup'), 200, scrollable: list);
    await tester.ensureVisible(find.text('Restore a backup'));
    await tester.pumpAndSettle();
    // Changing one's mind does nothing.
    await tester.tapAndSettle(find.text('Restore a backup'));
    expect(find.byType(SnackBar), findsNothing);
    chosen = saved.values.single;
    await tester.tapAndSettle(find.text('Restore a backup'));
    expect(find.text('Backup restored. 1 new game.'), findsOneWidget);
    expect(tester.container().read(gameLibraryProvider), hasLength(1));
    expect(tester.container().read(themeModeProvider), ThemeMode.dark);
  });

  testWidgets('says what went wrong', (tester) async {
    await start(tester);
    await tester.openAt('/settings/backup');
    await tester.scrollUntilVisible(find.text('Restore a backup'), 200, scrollable: list);
    await tester.ensureVisible(find.text('Restore a backup'));
    await tester.pumpAndSettle();
    chosen = utf8.encode('Something else');
    await tester.tapAndSettle(find.text('Restore a backup'));
    expect(find.textContaining('is not a RookLab backup'), findsOneWidget);

    final report = FlutterError.onError;
    FlutterError.onError = (_) {};
    failure = Exception('The disk is full');
    await tester.tapAndSettle(find.text('Save a backup'));
    FlutterError.onError = report;
    expect(find.text('The file could not be saved.'), findsOneWidget);
  });
}
