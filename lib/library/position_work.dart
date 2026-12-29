import 'package:dartchess/dartchess.dart' show NormalMove;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chess/position_key.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/storage/position_table.dart';

/// A game of the library, or one that was only loaded for the index.
sealed class IndexJob {
  const IndexJob();
}

final class KeptGameJob extends IndexJob {
  const KeptGameJob(this.id, this.pgn, {required this.link});

  final String id;
  final String pgn;
  final String? link;
}

final class LoadedGameJob extends IndexJob {
  const LoadedGameJob(this.game);

  final OnlineGame game;
}

/// Something to do with the index.
final class PositionWork {
  const PositionWork({this.jobs = const [], this.gone = const [], this.sweeps = false, this.page});

  final List<IndexJob> jobs;

  /// The games that are no longer in the library.
  final List<String> gone;

  /// Whether to remove the positions of games that are gone.
  final bool sweeps;

  /// Where to go on loading the games of a player.
  final ({GameSite site, String name, String? next})? page;

  void doIn(PositionTable table) {
    if (gone.isNotEmpty) table.removeIds(gone);
    if (jobs.isNotEmpty) table.add([for (final job in jobs) _read(job)]);
    if (sweeps) table.sweep();
    if (page case (:final site, :final name, :final next)) table.setPage(site.name, name, next);
  }
}

/// Of the games that are only here, the opening is of interest. After this many moves of either side it is over.
const _openingLength = 40;

/// Never throws. A game that cannot be read is kept without positions, or it would be tried again and again.
GameToIndex _read(IndexJob job) {
  final pgn = switch (job) {
    KeptGameJob(:final pgn) => pgn,
    LoadedGameJob(:final game) => game.pgn,
  };
  Game? game;
  try {
    game = readGame(pgn).game.toStart().toEnd();
  } on GameTextException {
    // The page of the game says what is wrong with it.
  }
  final tags = game?.tags ?? const <String, String>{};
  final all = game?.moves ?? const <MoveNode>[];
  final moves = job is LoadedGameJob ? all.take(_openingLength).toList() : all;
  return (
    game: switch (job) {
      KeptGameJob(:final id, :final link) => (
        key: 0,
        id: id,
        link: link,
        white: tags['White'],
        black: tags['Black'],
        whiteRating: int.tryParse(tags['WhiteElo'] ?? ''),
        blackRating: int.tryParse(tags['BlackElo'] ?? ''),
        playedAt: [tags['UTCDate'] ?? tags['Date'] ?? '', ?tags['UTCTime']].join(' '),
        result: game?.result ?? '*',
        timeControl: tags['TimeControl'],
      ),
      LoadedGameJob(:final game) => (
        key: 0,
        id: null,
        link: game.link,
        white: game.white.name,
        black: game.black.name,
        whiteRating: game.white.rating,
        blackRating: game.black.rating,
        playedAt: _inPgn(game.playedAt.toUtc()),
        result: game.result,
        timeControl: game.timeControl,
      ),
    },
    pgn: job is LoadedGameJob ? pgn : null,
    positions: [
      if (game != null) positionKey(game.start.position),
      for (final move in moves) positionKey(move.position),
    ],
    moves: [for (final move in moves) writeMove(move.move as NormalMove)],
  );
}

String _inPgn(DateTime time) {
  String two(int number) => '$number'.padLeft(2, '0');
  return '${time.year}.${two(time.month)}.${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}
