import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/training.dart';

/// What has to be known about a game to find out what it says.
typedef FactsJob = ({String id, String pgn, String analysis, String side});

/// Finds the facts about games, in the form in which they are written. Games that cannot be read are left
/// out. The `openings` are the names of positions by the first four fields of their FEN.
typedef FactsFinder = Future<Map<String, String>> Function(
  List<FactsJob> jobs,
  Map<String, String> openings,
);

/// Does it in the background, because it takes a while for many games. Tests do it at once.
final factsFinderProvider = Provider<FactsFinder>(
  (ref) =>
      (jobs, openings) => Isolate.run(() => findFacts(jobs, openings)),
);

Map<String, String> findFacts(List<FactsJob> jobs, Map<String, String> openings) {
  final facts = <String, String>{};
  for (final (:id, :pgn, :analysis, :side) in jobs) {
    try {
      final game = readGame(pgn).game;
      facts[id] = GameFacts.of(
        game,
        GameReport(game, GameAnalysis.read(analysis)),
        Side.values.byName(side),
        opening: _openingOf(game, openings),
      ).write();
    } on Object {
      // The report on the game says what is wrong with it. The others can still be counted.
      continue;
    }
  }
  return facts;
}

/// No opening has a name that begins later than this.
const _longestOpening = 40;

/// The name of the opening without that of the variation, because there are too many of those to compare.
String? _openingOf(Game game, Map<String, String> openings) {
  final moves = game.toStart().toEnd().moves;
  for (final node in moves.take(_longestOpening).toList().reversed) {
    final name = openings[node.position.fen.split(' ').take(4).join(' ')];
    if (name != null) return name.split(':').first;
  }
  return null;
}

/// What is known so far about the games of the user.
final class InsightsState {
  const InsightsState({required this.games, this.done = 0, this.total = 0, required this.open});

  final List<InsightGame> games;

  /// How many games have been looked at, and how many there are to look at. Both are 0 if that is over.
  final int done;
  final int total;

  /// The games of the user that have not been analysed. They say nothing yet.
  final List<String> open;

  bool get isComplete => total == 0;
}

/// Everything that the games of the user say, whatever the [insightFilterProvider] is.
final insightGamesProvider = NotifierProvider.autoDispose<InsightGames, InsightsState>(
  InsightGames.new,
);

class InsightGames extends Notifier<InsightsState> {
  /// The progress shows after each of these.
  static const _batch = 40;

  GameTable get _table => GameTable(ref.read(databaseProvider));

  /// Goes up when the library has changed, and the work has to begin again.
  int _round = 0;

  @override
  InsightsState build() {
    final rows = [
      for (final row in ref.watch(gameLibraryProvider))
        if (row.userSide != null && row.result != '*') row,
    ];
    final open = [
      for (final row in rows)
        if (!row.isAnalysed) row.id,
    ];
    final stored = _table.readFacts();
    final facts = <String, GameFacts>{};
    for (final row in rows) {
      final text = stored[row.id];
      if (!row.isAnalysed || text == null) continue;
      try {
        if (GameFacts.read(text) case final known?) facts[row.id] = known;
      } on Object catch (error, stackTrace) {
        // They are found again.
        reportStorageError(error, stackTrace, 'while reading what a game says');
      }
    }
    final missing = [
      for (final row in rows)
        if (row.isAnalysed && !facts.containsKey(row.id)) row.id,
    ];
    final round = ++_round;
    if (missing.isNotEmpty) unawaited(Future(() => _find(round, rows, facts, missing, open)));
    return InsightsState(games: _gamesOf(rows, facts), total: missing.length, open: open);
  }

  static List<InsightGame> _gamesOf(List<GameRow> rows, Map<String, GameFacts> facts) => [
    for (final row in rows)
      if (facts[row.id] case final facts?) ?InsightGame.of(row, facts),
  ];

  Future<void> _find(
    int round,
    List<GameRow> rows,
    Map<String, GameFacts> facts,
    List<String> missing,
    List<String> open,
  ) async {
    bool isNeeded() => ref.mounted && round == _round;
    if (!isNeeded()) return;
    final find = ref.read(factsFinderProvider);
    final openings = (await ref.read(openingBookProvider.future)).namesByPosition;
    final sides = {for (final row in rows) row.id: row.side!};
    for (var start = 0; start < missing.length; start += _batch) {
      if (!isNeeded()) return;
      final end = math.min(start + _batch, missing.length);
      final found = await find([
        for (final id in missing.sublist(start, end))
          if (_table.readTexts(id) case (:final pgn, :final analysis?))
            (id: id, pgn: pgn, analysis: analysis, side: sides[id]!),
      ], openings);
      // What was found for a game that has changed since would be wrong.
      if (!isNeeded()) return;
      ref.read(databaseProvider).inTransaction(() => found.forEach(_table.setFacts));
      for (final MapEntry(key: id, value: text) in found.entries) {
        facts[id] = GameFacts.read(text)!;
      }
      final isLast = end == missing.length;
      state = InsightsState(
        games: _gamesOf(rows, facts),
        done: isLast ? 0 : end,
        total: isLast ? 0 : missing.length,
        open: open,
      );
    }
  }
}

/// How far back to look.
enum InsightPeriod {
  all(null),
  year(365),
  quarter(90),
  month(30);

  const InsightPeriod(this.days);

  final int? days;
}

/// Which games count.
final class InsightFilter {
  const InsightFilter({this.side, this.speed, this.period = InsightPeriod.all});

  /// Null for both.
  final Side? side;

  /// Null for any.
  final GameSpeed? speed;

  final InsightPeriod period;

  bool get isActive => side != null || speed != null || period != InsightPeriod.all;

  bool lets(InsightGame game, DateTime now) {
    if (side != null && game.side != side) return false;
    if (speed != null && game.speed != speed) return false;
    final days = period.days;
    if (days == null) return true;
    final first = DateTime(now.year, now.month, now.day - days);
    String two(int number) => '$number'.padLeft(2, '0');
    final date = '${first.year}.${two(first.month)}.${two(first.day)}';
    return (game.facts.playedAt ?? '').compareTo(date) >= 0;
  }
}

/// Stays the same while the app is open.
final insightFilterProvider = NotifierProvider<InsightFilterChoice, InsightFilter>(
  InsightFilterChoice.new,
);

class InsightFilterChoice extends Notifier<InsightFilter> {
  @override
  InsightFilter build() => const InsightFilter();

  void select(InsightFilter filter) => state = filter;
}

/// What the games say that the filter lets through.
final insightsProvider = Provider.autoDispose<Insights>((ref) {
  final filter = ref.watch(insightFilterProvider);
  final now = ref.read(clockProvider)();
  return Insights(ref.watch(insightGamesProvider).games.where((game) => filter.lets(game, now)));
});
