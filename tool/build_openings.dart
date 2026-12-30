// Makes the opening book of the app, from two sources that are both in the public domain (CC0): the
// names from github.com/lichess-org/chess-openings, and how often each move was played, and how that
// ended, from a month of games on Lichess.
//
//     git clone https://github.com/lichess-org/chess-openings
//     curl --range 0-1200000000 https://database.lichess.org/standard/lichess_db_standard_rated_2026-11.pgn.zst \
//         | zstd -dc | dart run tool/build_openings.dart chess-openings
//
// That is the beginning of the month, with 600,000 games that count. zstd complains that the end is missing. A
// whole month takes more memory than most computers have.
//
// Commit the result: assets/training/openings.tsv with the names, and assets/training/book.txt with the
// moves for each position.
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;

/// How many half-moves of each game count.
const _depth = 36;

/// Weaker players and hurried games say less about openings.
const _minRating = 1800;

/// A position is in the book if so many games reached it, and a move if so many went on with it.
const _minGames = 10;
const _minMoveGames = 2;

/// How the games ended that reached a position.
class _Results {
  int white = 0;
  int draws = 0;
  int black = 0;

  int get total => white + draws + black;

  void add(_Results other) {
    white += other.white;
    draws += other.draws;
    black += other.black;
  }

  void count(String result) => switch (result) {
    '1-0' => white++,
    '0-1' => black++,
    _ => draws++,
  };
}

/// The moves of a game, and how it ended.
typedef _GameLine = ({String moves, String result});

String _keyOf(Position position) => position.fen.split(' ').take(4).join(' ');

Future<void> main(List<String> arguments) async {
  final names = <({String eco, String name, List<String> moves})>[
    for (final volume in ['a', 'b', 'c', 'd', 'e'])
      for (final line in File('${arguments.single}/$volume.tsv').readAsLinesSync().skip(1))
        if (line.split('\t') case [final eco, final name, final pgn])
          (eco: eco, name: name, moves: _movesOf(pgn)),
  ];

  final games = await _readGames();
  stderr.writeln('${games.length} games');

  final book = <String, Map<String, _Results>>{};
  final nameOf = <String, String>{};
  // Sorted, the games that begin in the same way are next to each other. So nothing has to be kept for the many
  // positions that are reached only once.
  games.sort((a, b) => a.moves.compareTo(b.moves));
  void visit(int first, int end, int length, Position position, int ply) {
    if (ply == _depth) return;
    final moves = book.putIfAbsent(_keyOf(position), () => {});
    var from = first;
    while (from < end) {
      final text = games[from].moves;
      if (text.length <= length) {
        from++;
        continue;
      }
      // With the space after it, because `b8=Q` begins like `b8=Q+`.
      final next = text.indexOf(' ', length) + 1;
      final start = text.substring(0, next);
      final results = _Results();
      var to = from;
      while (to < end && games[to].moves.startsWith(start)) {
        results.count(games[to++].result);
      }
      if (results.total >= 2) {
        if (position.parseSan(text.substring(length, next - 1)) case final move?) {
          final (after, written) = position.makeSan(move);
          moves.putIfAbsent(written, _Results.new).add(results);
          visit(from, to, next, after, ply + 1);
        }
      }
      from = to;
    }
  }

  visit(0, games.length, 0, Chess.initial, 0);
  book.removeWhere((_, moves) => moves.values.fold(0, (sum, it) => sum + it.total) < _minGames);
  for (final moves in book.values) {
    moves.removeWhere((_, results) => results.total < _minMoveGames);
  }

  // What has a name belongs in the book, however rare it is.
  for (final (:eco, :name, :moves) in names) {
    Position position = Chess.initial;
    for (final san in moves) {
      final (next, written) = position.makeSan(position.parseSan(san)!);
      book.putIfAbsent(_keyOf(position), () => {}).putIfAbsent(written, _Results.new);
      position = next;
    }
    nameOf[_keyOf(position)] = '$eco $name';
    book.putIfAbsent(_keyOf(position), () => {});
  }

  File('assets/training/openings.tsv').writeAsStringSync(
    [for (final it in names) '${it.eco}\t${it.name}\t${it.moves.join(' ')}\n'].join(),
  );
  final output = StringBuffer();
  for (final key in book.keys.toList()..sort()) {
    final moves = book[key]!.entries.toList()
      ..sort((a, b) {
        final byGames = b.value.total.compareTo(a.value.total);
        return byGames != 0 ? byGames : a.key.compareTo(b.key);
      });
    output.writeln(
      [
        key,
        nameOf[key] ?? '',
        [
          for (final MapEntry(key: san, value: it) in moves)
            '$san ${it.white} ${it.draws} ${it.black}',
        ].join(','),
      ].join('|'),
    );
  }
  File('assets/training/book.txt').writeAsStringSync(output.toString());
  stderr.writeln('${book.length} positions, ${nameOf.length} names');
}

final _notMoves = RegExp(r'\{[^}]*\}|\d+\.+|\$\d+|[?!]+');

List<String> _movesOf(String pgn) => pgn
    .replaceAll(_notMoves, ' ')
    .split(' ')
    .where((word) => word.isNotEmpty && !const {'1-0', '0-1', '1/2-1/2', '*'}.contains(word))
    .toList();

Future<List<_GameLine>> _readGames() async {
  final games = <_GameLine>[];
  var tags = <String, String>{};
  final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    if (line.startsWith('[')) {
      final space = line.indexOf(' ');
      tags[line.substring(1, space)] = line.substring(space + 2, line.length - 2);
    } else if (line.isNotEmpty) {
      final ratings = [tags['WhiteElo'], tags['BlackElo']].map((it) => int.tryParse(it ?? '') ?? 0);
      final isSlow = !(tags['Event'] ?? '').contains('Bullet');
      final result = tags['Result']!;
      tags = {};
      if (!isSlow || result == '*' || ratings.any((it) => it < _minRating)) continue;
      // Enough of the text for the opening, with room for comments.
      final isLong = line.length > 1600;
      final words = _movesOf(isLong ? line.substring(0, 1600) : line);
      // The last word may be cut off.
      if (isLong) words.removeLast();
      // Each move with a space after it. Joined anew, so that the rest of the line can be forgotten.
      games.add((moves: words.take(_depth).map((san) => '$san ').join(), result: result));
    }
  }
  return games;
}
