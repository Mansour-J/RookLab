import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/library/bot_records.dart';
import 'package:rooklab/storage/bot_game_table.dart';
import 'package:rooklab/storage/database.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  /// Puts a game into the library as version 1.8.0 did.
  void addOldGame(
    Database database,
    String id, {
    String white = 'You',
    String black = 'Maia 1500',
    String? side = 'white',
    String result = '1-0',
    String event = 'RookLab',
    Position start = Chess.initial,
    int addedAt = 1,
  }) {
    final MapEntry(key: from, value: squares) = start.legalMoves.entries.firstWhere(
      (entry) => entry.value.isNotEmpty,
    );
    final game = Game(start).play(NormalMove(from: from, to: squares.first!));
    final pgn = writePgn(
      Game.from(
        game.start,
        tags: {'Event': event, 'White': white, 'Black': black, 'Result': result},
      ),
    );
    database.execute(
      'INSERT INTO games (id, pgn, white, black, event, result, moves, side, added_at, changed_at) '
      'VALUES (?, ?, ?, ?, ?, ?, 1, ?, ?, 1)',
      [id, pgn, white, black, event, result, side, addedAt],
    );
  }

  Position position(String fen) => Chess.fromSetup(Setup.parseFen(fen));

  Map<String, BotRecord> update(void Function(Database old) fill) {
    final database = sqlite3.openInMemory();
    addTearDown(database.close);
    fill(prepareDatabase(database, upTo: 8));
    return BotGameTable(prepareDatabase(database)).readAll();
  }

  test('a database of version 1.8.0 already has records', () {
    final records = update((old) {
      addOldGame(old, 'a');
      addOldGame(old, 'b', result: '0-1');
      addOldGame(old, 'c', white: 'Maia 1500', black: 'You', side: 'black', result: '0-1');
      addOldGame(old, 'd', result: '1/2-1/2');
      addOldGame(old, 'e', black: 'Maia 1600');
      addOldGame(old, 'f', black: 'Stockfish level 3', result: '0-1', addedAt: 9);
      addOldGame(old, 'g', white: 'Bernstein level 2', black: 'Ada', side: 'black');
    });
    expect(records, {
      'Stockfish level 3': (won: 0, drawn: 0, lost: 1),
      'Bernstein level 2': (won: 0, drawn: 0, lost: 1),
      'Maia 1500': (won: 2, drawn: 1, lost: 1),
      'Maia 1600': (won: 1, drawn: 0, lost: 0),
    });
    expect(records.keys.first, 'Stockfish level 3');
  });

  test('but not of games that do not count', () {
    final records = update((old) {
      addOldGame(old, 'without a result', result: '*');
      addOldGame(old, 'of others', side: null);
      addOldGame(old, 'from elsewhere', event: 'Casual game');
      addOldGame(old, 'against a person', black: 'Ada');
      addOldGame(old, 'an endgame', start: position('4k3/8/8/8/8/8/4P3/4K3 w - - 0 1'));
      addOldGame(
        old,
        'without a knight',
        start: position('r1bqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'),
      );
      addOldGame(
        old,
        'with more queens',
        start: position('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RQBQKBQR w KQkq - 0 1'),
      );
      addOldGame(
        old,
        'after a move',
        start: position('rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1'),
      );
    });
    expect(records, isEmpty);
  });

  test('Chess960 has other starts, which nobody has set up', () {
    final records = update((old) {
      for (final number in [0, 17, 518, 959]) {
        addOldGame(old, '$number', black: 'Stockfish level 1', start: Chess960.start(number));
      }
    });
    expect(records, {'Stockfish level 1': (won: 4, drawn: 0, lost: 0)});
  });

  test('records can begin anew', () {
    final database = openTemporaryDatabase();
    addTearDown(database.close);
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(database)]);
    addTearDown(container.dispose);
    final records = container.read(botRecordsProvider.notifier)
      ..add('a', bot: 'Echo 900', outcome: BotGameOutcome.won)
      ..add('b', bot: 'Echo 900', outcome: BotGameOutcome.lost);
    expect(container.read(botRecordsProvider), {'Echo 900': (won: 1, drawn: 0, lost: 1)});
    records.reset();
    expect(container.read(botRecordsProvider), isEmpty);
    container.invalidate(botRecordsProvider);
    expect(container.read(botRecordsProvider), isEmpty);
  });
}
