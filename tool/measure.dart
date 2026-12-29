// Measures how the app does with many games, in a release build and with a database of its own:
//
//     flutter run --release -d windows -t tool/measure.dart
//
// ARCHITECTURE.md has the results. Only a release build says something about speed.
import 'dart:async';
import 'dart:io' show exit;
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/app/load_app.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_finder.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/saved_text.dart';
import 'package:rooklab/training/training.dart';

const _count = 5000;

void _say(String text) => debugPrint(text);

T _time<T>(String name, T Function() action) {
  final watch = Stopwatch()..start();
  final result = action();
  _say('${'${watch.elapsedMilliseconds}'.padLeft(6)} ms  $name');
  return result;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final app = await loadApp(
    openGames: () async => openTemporaryDatabase(),
    openText: (_) async => SavedText(write: (_) async {}),
  ) as UncontrolledProviderScope;
  final container = app.container;
  final library = container.read(gameLibraryProvider.notifier);
  final random = Random(1);

  final text = [for (var i = 0; i < _count; i++) _pgn(i, random)].join('\n\n');
  final games = _time(
    'read $_count games from a PGN file',
    () => [for (final result in readGames(text)) result.reading!.game],
  );
  final added = _time('add them', () => library.add(games, userName: 'Me'));
  final analyses = [for (final game in games) _analysis(game, random)];
  _time('save one analysis', () => library.setAnalysis(added[0].id, games[0], analyses[0]));

  final database = container.read(databaseProvider)..execute('BEGIN');
  for (final (index, (:id, isNew: _)) in added.indexed) {
    database.execute(
      'UPDATE games SET analysis = ?, white_accuracy = 80, black_accuracy = 70 WHERE id = ?',
      [analyses[index].write(), id],
    );
  }
  database.execute('COMMIT');
  container.invalidate(gameLibraryProvider);
  _time('read the list of games', () => container.read(gameLibraryProvider));
  _time('open a report', () {
    final (:game, :analysis, row: _) = library.read(added.first.id)!;
    return GameReport(game, analysis!).annotate(game);
  });
  _time('find the mistakes to train', () => container.read(trainingProvider));
  final positions = [
    for (final game in games.take(25))
      for (final MoveNode(:position) in game.toEnd().moves) position,
  ];
  for (final kinds in [
    for (final kind in MarkKind.values) {kind},
    MarkKind.values.toSet(),
  ]) {
    _time(
      'find ${kinds.length == 1 ? kinds.single.name : 'all marks'} in ${positions.length} positions',
      () => positions.map((position) => marksIn(position, kinds).length).fold(0, max),
    );
  }
  final backup = _time('make a backup', () => container.read(backupProvider).make());
  _say('           of ${backup.length ~/ 1024} kB');

  final slow = <String>[];
  var place = 'the first screen';
  WidgetsBinding.instance.addTimingsCallback((timings) {
    for (final timing in timings) {
      final build = timing.buildDuration.inMilliseconds;
      final raster = timing.rasterDuration.inMilliseconds;
      if (build > 16 || raster > 16) slow.add('$place: $build ms to build, $raster ms to draw');
    }
  });
  runApp(app);
  await Future<void>.delayed(const Duration(seconds: 2));
  for (final path in ['/games', '/training', '/training/progress', '/settings', '/board']) {
    place = path;
    container.read(routerProvider).go(path);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
  }

  place = '/games/insights';
  container.read(routerProvider).go(place);
  final watch = Stopwatch()..start();
  final insights = container.listen(insightGamesProvider(const UserGames()), (_, _) {});
  while (!insights.read().isComplete) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  _say(
    '${'${watch.elapsedMilliseconds}'.padLeft(6)} ms  find out what they say, in the background',
  );
  await Future<void>.delayed(const Duration(seconds: 2));
  _say('Frames that took longer than 16 ms:');
  slow.forEach(_say);
  exit(0);
}

/// A game of 80 random moves.
String _pgn(int index, Random random) {
  Position position = Chess.initial;
  final moves = StringBuffer();
  for (var i = 0; i < 80 && position.hasSomeLegalMoves; i++) {
    final legal = [
      for (final MapEntry(key: from, value: targets) in position.legalMoves.entries)
        for (final to in targets.squares) (from, to),
    ];
    final (from, to) = legal[random.nextInt(legal.length)];
    final isPromotion = position.board.pawns.has(from) && SquareSet.backranks.has(to);
    final (next, san) = position.makeSan(
      NormalMove(from: from, to: to, promotion: isPromotion ? Role.queen : null),
    );
    moves.write('${i.isEven ? '${i ~/ 2 + 1}. ' : ''}$san ');
    position = next;
  }
  final result = index % 3 == 0 ? '1-0' : '0-1';
  final (white, black) = index.isEven ? ('Me', 'P${index % 300}') : ('P${index % 300}', 'Me');
  return '[White "$white"]\n[Black "$black"]\n[Date "2025.${index % 12 + 1}.10"]\n'
      '[TimeControl "300+3"]\n[Result "$result"]\n\n$moves $result';
}

GameAnalysis _analysis(Game game, Random random) {
  var score = 0;
  return GameAnalysis(
    limit: const EngineLimit(depth: 16),
    positions: [
      for (var i = 0; i <= game.toEnd().moves.length; i++)
        AnalysedPosition(PawnScore(score += random.nextInt(161) - 80)),
    ],
  );
}
