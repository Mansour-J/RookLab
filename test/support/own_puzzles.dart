import 'dart:io';
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:sqlite3/sqlite3.dart';

import 'app.dart';
import 'engine.dart';
import 'games.dart';

/// A puzzle from a game that has nothing but a name.
({OwnPuzzleRow puzzle, int ply, String played}) ownPuzzle(
  String id, {
  double quality = 50,
  String line = 'a1a8',
  int ply = 6,
}) => (
  puzzle: (
    id: id,
    site: '',
    player: 'Ada',
    fen: '7k/2p3pp/8/8/8/8/8/RR4K1 w - - 0 1',
    line: line,
    alternatives: '-',
    themes: 'mateIn1',
    difficulty: 1,
    quality: quality,
    isOnlyMove: true,
  ),
  ply: ply,
  played: 'g1f2',
);

/// Writes a file like those of `tool/build_puzzle_files.py`, with these puzzles.
File writePuzzleFile(
  String path,
  List<({String id, int rating, Set<String> themes})> puzzles, {
  String fen = '5rk1/7p/6PK/5P2/8/8/8/8 b - - 4 62',
  String moves = 'g8f8 g6g7',
}) {
  final names = {for (final puzzle in puzzles) ...puzzle.themes}.toList();
  final sorted = [...puzzles]..sort((a, b) => a.rating.compareTo(b.rating));
  final file = sqlite3.open(path)
    ..execute('''
      CREATE TABLE themes (bit INTEGER NOT NULL PRIMARY KEY, name TEXT NOT NULL) STRICT;
      CREATE TABLE ratings (
        rating INTEGER NOT NULL PRIMARY KEY, first INTEGER NOT NULL, count INTEGER NOT NULL) STRICT;
      CREATE TABLE themed (
        cell INTEGER NOT NULL PRIMARY KEY, count INTEGER NOT NULL, places BLOB NOT NULL) STRICT;
      CREATE TABLE puzzles (
        key INTEGER NOT NULL PRIMARY KEY, id TEXT NOT NULL, rating INTEGER NOT NULL,
        fen TEXT NOT NULL, moves TEXT NOT NULL, themes INTEGER NOT NULL) STRICT;
    ''');
  for (final (bit, name) in names.indexed) {
    file.execute('INSERT INTO themes VALUES (?, ?)', [bit, name]);
  }
  for (final (key, (:id, :rating, :themes)) in sorted.indexed) {
    final bits = themes.fold(0, (bits, theme) => bits | 1 << names.indexOf(theme));
    file.execute('INSERT INTO puzzles VALUES (?, ?, ?, ?, ?, ?)', [
      key,
      id,
      rating,
      fen,
      moves,
      bits,
    ]);
  }
  for (final rating in {for (final puzzle in sorted) puzzle.rating}) {
    final first = sorted.indexWhere((it) => it.rating == rating);
    final here = sorted.where((it) => it.rating == rating).toList();
    file.execute('INSERT INTO ratings VALUES (?, ?, ?)', [rating, first, here.length]);
    for (final (bit, name) in names.indexed) {
      final places = [
        for (final (place, puzzle) in here.indexed)
          if (puzzle.themes.contains(name)) place,
      ];
      if (places.isEmpty) continue;
      file.execute('INSERT INTO themed VALUES (?, ?, ?)', [
        bit * 10000 + rating,
        places.length,
        Uint8List.fromList([
          for (final place in places) ...[place & 255, place >> 8],
        ]),
      ]);
    }
  }
  file.close();
  return File(path);
}

/// A game in which White missed a mate in one with `a1a8`, and played `g1f2`.
///
/// With a [link] it was played by `Ada` on a site.
Game missedMateGame({String white = 'Ada', String black = 'Bob', String? link, String? date}) =>
    readGame(
      '[White "$white"]\n[Black "$black"]\n[Result "1-0"]\n'
      '${link == null ? '' : '[Site "$link"]\n'}${date == null ? '' : '[Date "$date"]\n'}'
      '[SetUp "1"]\n[FEN "7k/2p3pp/8/8/8/8/8/RR4K1 w - - 0 1"]\n\n1. Kf2 c6 1-0',
    ).game;

/// What the engine said about that game.
GameAnalysis missedMateAnalysis() => GameAnalysis.read(
  '{"version": 1, "depth": 16, "positions": ["w1 a1a8", "900 c7c6", "900 a1a7"]}',
);

extension AnsweringEngine on FakeEngine {
  /// Finds the mate that was missed, in both of the searches that this takes.
  void findMissedMate() {
    report(
      int.parse(go.split(' ').last),
      ['mate 1 pv a1a8', 'cp 90 pv a1a7', 'cp 80 pv a1a6'] +
          (commands.lastWhere((it) => it.contains('MultiPV')).endsWith('5')
              ? ['cp 70 pv a1a5', 'cp 60 pv a1a4']
              : []),
    );
    finish('a1a8');
  }
}

extension OwnPuzzleTester on WidgetTester {
  /// Has [count] puzzles from a game of the user that they have not decided about, `0` to begin with.
  Future<void> addOwnPuzzles(int count) async {
    final game = missedMateGame();
    final [(:id, isNew: _)] = library.add([game]);
    library
      ..setSide(id, Side.white)
      ..setAnalysis(id, game, missedMateAnalysis());
    OwnPuzzleTable(database).setFound(id, 'white', [
      for (var i = 0; i < count; i++) ownPuzzle('$i', quality: 90.0 - i),
    ], now: DateTime(2026));
    container().read(ownPuzzlesProvider.notifier).refresh();
    await pumpAndSettle();
  }
}
