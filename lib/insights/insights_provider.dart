import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_outcome.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_group.dart';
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

/// What is known so far about the games of a [GameGroup].
final class InsightsState {
  const InsightsState({required this.games, this.done = 0, this.total = 0, required this.open});

  final List<InsightGame> games;

  /// How many games have been looked at, and how many there are to look at. Both are 0 if that is over.
  final int done;
  final int total;

  /// The games that have not been analysed. They say nothing yet.
  final List<String> open;

  bool get isComplete => total == 0;
}

/// The facts about games of others than the user. The database only has those about the side of the
/// user, and these are found again when the app starts. The accuracies change with the analysis.
final _factsOfOthersProvider = Provider<Map<(String, Side, double?, double?), GameFacts>>(
  (ref) => {},
);

/// Everything that the games of a group say, whatever the [insightFilterProvider] is.
final insightGamesProvider = NotifierProvider.autoDispose
    .family<InsightGames, InsightsState, GameGroup>(InsightGames.new);

class InsightGames extends Notifier<InsightsState> {
  InsightGames(this._group);

  final GameGroup _group;

  /// The progress shows after each of these.
  static const _batch = 40;

  GameTable get _table => GameTable(ref.read(databaseProvider));

  /// Goes up when the library has changed, and the work has to begin again.
  int _round = 0;

  @override
  InsightsState build() {
    final games = [
      for (final (:row, :side) in ref.watch(groupedGamesProvider(_group)))
        if (side != null && row.result != '*') (row: row, side: side),
    ];
    final open = [
      for (final (:row, side: _) in games)
        if (!row.isAnalysed) row.id,
    ];
    final stored = _table.readFacts();
    final facts = <String, GameFacts>{};
    final ofOthers = ref.read(_factsOfOthersProvider);
    for (final game in games) {
      final (:row, :side) = game;
      if (side != row.userSide) {
        if (ofOthers[_keyOf(game)] case final known?) facts[row.id] = known;
        continue;
      }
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
      for (final game in games)
        if (game.row.isAnalysed && !facts.containsKey(game.row.id)) game,
    ];
    final round = ++_round;
    if (missing.isNotEmpty) unawaited(Future(() => _find(round, games, facts, missing, open)));
    return InsightsState(games: _gamesOf(games, facts), total: missing.length, open: open);
  }

  static (String, Side, double?, double?) _keyOf(_Game game) =>
      (game.row.id, game.side, game.row.whiteAccuracy, game.row.blackAccuracy);

  static List<InsightGame> _gamesOf(List<_Game> games, Map<String, GameFacts> facts) => [
    for (final (:row, :side) in games)
      if (facts[row.id] case final facts?) ?InsightGame.of(row, side, facts),
  ];

  Future<void> _find(
    int round,
    List<_Game> games,
    Map<String, GameFacts> facts,
    List<_Game> missing,
    List<String> open,
  ) async {
    bool isNeeded() => ref.mounted && round == _round;
    if (!isNeeded()) return;
    final find = ref.read(factsFinderProvider);
    final openings = (await ref.read(openingBookProvider.future)).namesByPosition;
    for (var start = 0; start < missing.length; start += _batch) {
      if (!isNeeded()) return;
      final end = math.min(start + _batch, missing.length);
      final batch = missing.sublist(start, end);
      final found = await find([
        for (final (:row, :side) in batch)
          if (_table.readTexts(row.id) case (:final pgn, :final analysis?))
            (id: row.id, pgn: pgn, analysis: analysis, side: side.name),
      ], openings);
      // What was found for a game that has changed since would be wrong.
      if (!isNeeded()) return;
      final ofOthers = ref.read(_factsOfOthersProvider);
      ref.read(databaseProvider).inTransaction(() {
        for (final game in batch) {
          final (:row, :side) = game;
          final text = found[row.id];
          if (text == null) continue;
          final known = facts[row.id] = GameFacts.read(text)!;
          if (side == row.userSide) {
            _table.setFacts(row.id, text);
          } else {
            ofOthers[_keyOf(game)] = known;
          }
        }
      });
      final isLast = end == missing.length;
      state = InsightsState(
        games: _gamesOf(games, facts),
        done: isLast ? 0 : end,
        total: isLast ? 0 : missing.length,
        open: open,
      );
    }
  }
}

/// A game with the side that it is looked at from.
typedef _Game = ({GameRow row, Side side});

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
  const InsightFilter({this.side, this.speed, this.period = InsightPeriod.all, this.outcome});

  /// Null for both.
  final Side? side;

  /// Null for any.
  final GameSpeed? speed;

  final InsightPeriod period;

  /// Null for any.
  final GameOutcome? outcome;

  bool get isActive =>
      side != null || speed != null || period != InsightPeriod.all || outcome != null;

  /// Whether a game counts that somebody played as [side] with this [speed] and [outcome]. The [date] is as in PGN,
  /// and [firstDate] is that of [firstDateAt].
  bool lets({
    required Side? side,
    required GameSpeed? speed,
    required String? date,
    required String firstDate,
    GameOutcome? outcome,
  }) =>
      (this.side == null || side == this.side) &&
      (this.speed == null || speed == this.speed) &&
      (this.outcome == null || outcome == this.outcome) &&
      (date ?? '').compareTo(firstDate) >= 0;

  /// The first day that counts, as in PGN. Every date comes after an empty one.
  String firstDateAt(DateTime now) {
    final days = period.days;
    if (days == null) return '';
    final first = DateTime(now.year, now.month, now.day - days);
    String two(int number) => '$number'.padLeft(2, '0');
    return '${first.year}.${two(first.month)}.${two(first.day)}';
  }
}

/// Stays the same while the app is open. Each group has its own.
final insightFilterProvider =
    NotifierProvider.family<InsightFilterChoice, InsightFilter, GameGroup>(
      (_) => InsightFilterChoice(),
    );

class InsightFilterChoice extends Notifier<InsightFilter> {
  @override
  InsightFilter build() => const InsightFilter();

  void select(InsightFilter filter) => state = filter;
}

/// What all games say, whatever the filter is. For pages that do not show the filter.
final allInsightsProvider = Provider.autoDispose.family<Insights, GameGroup>(
  (ref, group) => Insights(ref.watch(insightGamesProvider(group)).games),
);

/// What the games say that the filter lets through.
final insightsProvider = Provider.autoDispose.family<Insights, GameGroup>((ref, group) {
  final filter = ref.watch(insightFilterProvider(group));
  final firstDate = filter.firstDateAt(ref.read(clockProvider)());
  return Insights(
    ref
        .watch(insightGamesProvider(group))
        .games
        .where(
          (game) => filter.lets(
            side: game.side,
            speed: game.speed,
            date: game.facts.playedAt,
            firstDate: firstDate,
            outcome: GameOutcome.of(game.row.result, game.side),
          ),
        ),
  );
});
