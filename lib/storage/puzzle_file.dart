import 'dart:math' as math;

import 'package:sqlite3/sqlite3.dart';

/// A puzzle as it is in a file that was downloaded.
typedef PuzzleRow = ({String id, int rating, String fen, String moves, List<String> themes});

/// Which puzzles to choose from the file at [path]. Can be sent to another isolate.
typedef PuzzleQuery = ({
  String path,
  int lowest,
  int highest,
  int count,

  /// The same number gives the same puzzles.
  int seed,

  /// As the file calls it.
  String? theme,
  Set<String> except,
});

/// Chooses puzzles from a file that `tool/build_puzzle_files.py` made. Nothing is ever written to it.
///
/// The puzzles are numbered in the order of their ratings, and there is a list of the places of each theme
/// within each rating. So whatever is asked for, it is enough to count and to look up, and that takes as
/// long with six million puzzles as with a thousand.
///
/// Throws a [SqliteException] if the file cannot be read.
List<PuzzleRow> choosePuzzles(PuzzleQuery query) =>
    _read(query.path, (file) => _choose(file, query));

/// How many puzzles there are to choose from. The count, the seed and the exceptions of the [query] do not matter.
///
/// Throws a [SqliteException] if the file cannot be read.
int countPuzzles(PuzzleQuery query) => _read(
  query.path,
  (file) => _groups(file, query, _readThemes(file)).fold(0, (sum, group) => sum + group.count),
);

T _read<T>(String path, T Function(Database file) action) {
  final file = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    return action(file);
  } finally {
    file.close();
  }
}

/// The place of each theme among the bits of a puzzle.
Map<String, int> _readThemes(Database file) => {
  for (final row in file.select('SELECT bit, name FROM themes'))
    row['name'] as String: row['bit'] as int,
};

/// A rating, or a theme within a rating. The [cell] is where the places of the theme are.
typedef _Group = ({int first, int count, int? cell});

List<PuzzleRow> _choose(Database file, PuzzleQuery query) {
  final themes = _readThemes(file);
  final groups = _groups(file, query, themes);
  final total = groups.fold(0, (sum, group) => sum + group.count);
  final random = math.Random(query.seed);
  final place = file.prepare('SELECT substr(places, ?, 2) AS place FROM themed WHERE cell = ?');
  final puzzle = file.prepare('SELECT id, rating, fen, moves, themes FROM puzzles WHERE key = ?');

  int keyOf(int number) {
    var left = number;
    for (final (:first, :count, :cell) in groups) {
      if (left >= count) {
        left -= count;
        continue;
      }
      if (cell == null) return first + left;
      final [low, high] = place.select([2 * left + 1, cell]).single['place'] as List<int>;
      return first + low + 256 * high;
    }
    throw RangeError.index(number, groups);
  }

  final chosen = <PuzzleRow>[];
  // Draws numbers without giving one twice, as if they were cards: the last of those that are left takes
  // the place of the one that was drawn.
  final moved = <int, int>{};
  for (var left = total; left > 0 && chosen.length < query.count; left--) {
    final drawn = random.nextInt(left);
    final number = moved[drawn] ?? drawn;
    moved[drawn] = moved[left - 1] ?? left - 1;
    final row = puzzle.select([keyOf(number)]).single;
    if (query.except.contains(row['id'])) continue;
    final bits = row['themes'] as int;
    chosen.add((
      id: row['id'] as String,
      rating: row['rating'] as int,
      fen: row['fen'] as String,
      moves: row['moves'] as String,
      themes: [
        for (final MapEntry(key: name, value: bit) in themes.entries)
          if (bits >> bit & 1 == 1) name,
      ],
    ));
  }
  // As long as they are there, so is the file, and Windows does not let anyone delete it.
  place.close();
  puzzle.close();
  return chosen;
}

List<_Group> _groups(Database file, PuzzleQuery query, Map<String, int> themes) {
  final range = [math.max(0, query.lowest), math.min(9999, query.highest)];
  if (query.theme == null) {
    return [
      for (final row in file.select(
        'SELECT first, count FROM ratings WHERE rating BETWEEN ? AND ?',
        range,
      ))
        (first: row['first'] as int, count: row['count'] as int, cell: null),
    ];
  }
  final bit = themes[query.theme];
  if (bit == null) return const [];
  return [
    for (final row in file.select(
      'SELECT cell, first, themed.count FROM themed JOIN ratings ON rating = cell - ?1 '
      'WHERE cell BETWEEN ?1 + ?2 AND ?1 + ?3',
      [bit * 10000, ...range],
    ))
      (first: row['first'] as int, count: row['count'] as int, cell: row['cell'] as int),
  ];
}
