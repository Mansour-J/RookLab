import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/storage/game_table.dart';

import 'app.dart';
import 'games.dart';

extension InsightsTester on WidgetTester {
  /// Has a short game in the library that the user played as White, and that says all this. The engine
  /// found nothing wrong with its four half-moves.
  ///
  /// The [date] is as in PGN, and no two games may have the same [number].
  String addGameThatSays({
    required int number,
    String result = '1-0',
    String date = '2025.12.01',
    String timeControl = '180+2',
    GameSite site = GameSite.lichess,
    (int, int)? ratings,
    String? opening,
    int? turningPoint,
    List<MistakeFact> mistakes = const [],
    List<ChanceFact> chances = const [],
    List<int> missedMates = const [],
    List<int> hastyBlunders = const [],
    double best = 0.6,
    double end = 0.1,
    bool resigned = false,
    Map<GamePart, MoveTotals> parts = const {},
    Map<ThinkingTime, MoveTotals> times = const {},
  }) {
    final link = switch (site) {
      GameSite.lichess => '[Site "${site.address}${10000000 + number}"]',
      GameSite.chessCom => '[Site "${site.title}"]\n[Link "${site.address}game/live/$number"]',
    };
    final game = readGame(
      '[Event "Game $number"]\n$link\n[Date "$date"]\n[White "Ada"]\n'
      '[Black "Opponent $number"]\n[Result "$result"]\n[TimeControl "$timeControl"]\n\n'
      '1. e4 e5 2. Nf3 Nc6 $result',
    ).game;
    final [(:id, isNew: _)] = library.add([game]);
    library
      ..setSide(id, Side.white)
      ..setAnalysis(
        id,
        game,
        GameAnalysis(
          limit: const EngineLimit(depth: 16),
          positions: List.filled(5, const AnalysedPosition(PawnScore(20))),
        ),
      );
    final facts = GameFacts(
      playedAt: date,
      rating: ratings?.$1,
      opponentRating: ratings?.$2,
      opening: opening,
      mistakes: mistakes,
      turningPoint: turningPoint,
      chances: chances,
      missedMates: missedMates,
      hastyBlunders: hastyBlunders,
      best: (ply: 2, chances: best),
      end: (ply: 4, chances: end),
      resigned: resigned,
      parts: {for (final part in GamePart.values) part: parts[part] ?? const MoveTotals()},
      times: {for (final time in ThinkingTime.values) time: times[time] ?? const MoveTotals()},
    );
    GameTable(database).setFacts(id, facts.write());
    return id;
  }
}
