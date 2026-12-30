import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_link.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// A game that was read from the library.
typedef LibraryGame = ({GameRow row, Game game, GameAnalysis? analysis});

/// A game that was deleted, and can be put back.
final class DeletedGame {
  const DeletedGame._(this._row, this._texts, this._addedAt);

  final GameRow _row;
  final GameTexts _texts;
  final DateTime _addedAt;
}

/// The games that the user keeps, the newest first.
final gameLibraryProvider = NotifierProvider<GameLibrary, List<GameRow>>(GameLibrary.new);

class GameLibrary extends Notifier<List<GameRow>> {
  GameTable get _table => GameTable(ref.read(databaseProvider));

  @override
  List<GameRow> build() {
    ref.watch(restoredProvider);
    return GameTable(ref.watch(databaseProvider)).readAll();
  }

  String? pgnOf(String id) => _table.readTexts(id)?.pgn;

  GameRow? row(String id) => state.where((row) => row.id == id).firstOrNull;

  /// Null if there is no such game (any more).
  LibraryGame? read(String id) {
    final row = this.row(id);
    final texts = _table.readTexts(id);
    if (row == null || texts == null) return null;
    final game = readGame(texts.pgn).game;
    GameAnalysis? analysis;
    try {
      if (texts.analysis case final text?) {
        analysis = GameAnalysis.read(text);
        GameReport(game, analysis);
      }
    } on Object catch (error, stackTrace) {
      // It can be made again.
      reportStorageError(error, stackTrace, 'while reading the analysis of a game');
      analysis = null;
    }
    return (row: row, game: game, analysis: analysis);
  }

  /// Keeps [games]. Returns the identifier of each, which is that of an earlier one if the same game is
  /// there already.
  ///
  /// With [matchLinks] a game with the same link counts as the same game, even if the user has added
  /// something to it since. [userName] is the user's name in these games, if they have said so.
  List<({String id, bool isNew})> add(
    Iterable<Game> games, {
    bool matchLinks = false,
    String? userName,
  }) {
    final now = DateTime.now();
    final added = ref
        .read(databaseProvider)
        .inTransaction(
          () => [
            for (final game in games)
              _add(game, now, matchLinks: matchLinks, userName: userName?.toLowerCase()),
          ],
        );
    if (added.any((it) => it.isNew)) state = _table.readAll();
    return added;
  }

  ({String id, bool isNew}) _add(
    Game game,
    DateTime now, {
    required bool matchLinks,
    required String? userName,
  }) {
    final link = linkOf(game.tags);
    if (matchLinks && link != null) {
      if (_table.findLink(link) case final id?) return (id: id, isNew: false);
    }
    final pgn = writePgn(game);
    final white = game.tags['White'];
    final black = game.tags['Black'];
    if (_table.find(pgn: pgn, white: white, black: black) case final id?) {
      return (id: id, isNew: false);
    }
    final id = newId();
    final row = (
      id: id,
      white: white,
      black: black,
      event: game.tags['Event'],
      date: game.tags['Date'],
      result: game.result,
      moves: game.toStart().toEnd().moves.length,
      side: switch (userName) {
        final name? when name == white?.toLowerCase() => 'white',
        final name? when name == black?.toLowerCase() => 'black',
        _ => _sideOfUser(white, black, GameSite.ofLink(link))?.name,
      },
      isAnalysed: false,
      whiteAccuracy: null,
      blackAccuracy: null,
      link: link,
      timeControl: game.tags['TimeControl'],
    );
    _table.insert(row, (pgn: pgn, analysis: null), addedAt: now);
    return (id: id, isNew: true);
  }

  /// Someone who has said once which player they are does not have to say it for each game. The same name
  /// on another [site] may be somebody else.
  Side? _sideOfUser(String? white, String? black, GameSite? site) {
    final names = {
      for (final player in ref.read(playersProvider))
        if (player.isUser && (site == null || player.site == site.name)) player.name.toLowerCase(),
    };
    bool isUser(String? name) =>
        name != null && (names.contains(name.toLowerCase()) || _table.isUser(name));
    final isWhite = isUser(white);
    return isWhite == isUser(black) ? null : (isWhite ? Side.white : Side.black);
  }

  /// The user is [name] in all games with a link that starts with [linkStart], and in those without one.
  void setUser(String name, {required String linkStart}) {
    _table.setUser(name, linkStart: linkStart);
    state = _table.readAll();
  }

  /// The user is not [name] after all, in the same games as in [setUser].
  void clearUser(String name, {required String linkStart}) {
    _table.clearUser(name, linkStart: linkStart);
    // A game without a link can also be from the other site, where they still have this name.
    final sites = GameSite.values.asNameMap();
    for (final player in ref.read(playersProvider)) {
      if ((sites[player.site], player.isUser) case (final site?, true)
          when player.name.toLowerCase() == name.toLowerCase()) {
        _table.setUser(player.name, linkStart: site.address);
      }
    }
    state = _table.readAll();
  }

  /// Remembers which side the user played, or that it was neither.
  void setSide(String id, Side? side) {
    _table.setSide(id, side?.name);
    state = _table.readAll();
  }

  void setAnalysis(String id, Game game, GameAnalysis analysis) {
    final report = GameReport(game, analysis);
    _table.setAnalysis(
      id,
      analysis.write(),
      whiteAccuracy: report[Side.white].accuracy,
      blackAccuracy: report[Side.black].accuracy,
    );
    state = _table.readAll();
  }

  /// Returns what [restore] needs to put the game back.
  DeletedGame? delete(String id) {
    final row = this.row(id);
    final texts = _table.readTexts(id);
    final addedAt = _table.addedAt(id);
    if (row == null || texts == null || addedAt == null) return null;
    _table.delete(id);
    state = _table.readAll();
    return DeletedGame._(row, texts, addedAt);
  }

  void restore(DeletedGame game) {
    _table.insert(game._row, game._texts, addedAt: game._addedAt);
    state = _table.readAll();
  }
}

extension UserSide on GameRow {
  /// The side that the user played, if that is known.
  Side? get userSide => Side.values.where((it) => it.name == side).firstOrNull;
}
