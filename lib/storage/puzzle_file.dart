import 'dart:math' as math;
import 'dart:typed_data';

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

  /// As the file calls them. A puzzle has to be about one of them. If there are none, any puzzle will do.
  Set<String> themes,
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
int countPuzzles(PuzzleQuery query) => _read(query.path, (file) {
  final groups = _groups(file, query, _readThemes(file));
  // With one theme or none, no puzzle is in two groups.
  return query.themes.length < 2
      ? groups.fold(0, (sum, group) => sum + group.count)
      : _countOnce(file, groups);
});

/// How many puzzles there are in all [groups] together, each counted once.
int _countOnce(Database file, List<_Group> groups) {
  if (groups.isEmpty) return 0;
  final first = groups.map((group) => group.first).reduce(math.min);
  // A bit for each puzzle between the first and the last.
  final end = groups.map((group) => group.first + _mostInRating).reduce(math.max);
  final seen = Uint8List((end - first) ~/ 8 + 1);
  final places = file.prepare('SELECT places FROM themed WHERE cell = ?');
  var count = 0;
  for (final group in groups) {
    final list = places.select([group.cell]).single['places'] as Uint8List;
    for (var i = 0; i < list.length; i += 2) {
      final number = group.first - first + list[i] + 256 * list[i + 1];
      final bit = 1 << (number & 7);
      if (seen[number >> 3] & bit != 0) continue;
      seen[number >> 3] |= bit;
      count++;
    }
  }
  places.close();
  return count;
}

/// A place within a rating takes two bytes.
const _mostInRating = 1 << 16;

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

/// A rating, or a theme within a rating. The [bit] is that of the theme, and the [cell] is where its places are.
typedef _Group = ({int first, int count, int? bit, int? cell});

List<PuzzleRow> _choose(Database file, PuzzleQuery query) {
  final themes = _readThemes(file);
  final groups = _groups(file, query, themes);
  // How many there are up to the end of each group.
  final ends = <int>[];
  for (final group in groups) {
    ends.add((ends.lastOrNull ?? 0) + group.count);
  }
  final asked = [for (final theme in query.themes) ?themes[theme]];
  final random = math.Random(query.seed);
  final place = file.prepare('SELECT substr(places, ?, 2) AS place FROM themed WHERE cell = ?');
  final puzzle = file.prepare('SELECT id, rating, fen, moves, themes FROM puzzles WHERE key = ?');

  /// The number of the group that it is in.
  int groupOf(int number) {
    var (low, high) = (0, ends.length - 1);
    while (low < high) {
      final middle = (low + high) ~/ 2;
      ends[middle] > number ? high = middle : low = middle + 1;
    }
    return low;
  }

  /// The puzzle at a [position] within a group.
  int keyOf(_Group group, int position) {
    if (group.cell == null) return group.first + position;
    final [low, high] = place.select([2 * position + 1, group.cell]).single['place'] as List<int>;
    return group.first + low + 256 * high;
  }

  final chosen = <PuzzleRow>[];
  // Draws numbers without giving one twice, as if they were cards: the last of those that are left takes
  // the place of the one that was drawn.
  final moved = <int, int>{};
  for (var left = ends.lastOrNull ?? 0; left > 0 && chosen.length < query.count; left--) {
    final drawn = random.nextInt(left);
    final number = moved[drawn] ?? drawn;
    moved[drawn] = moved[left - 1] ?? left - 1;
    final index = groupOf(number);
    final group = groups[index];
    final row = puzzle.select([keyOf(group, number - ends[index] + group.count)]).single;
    if (query.except.contains(row['id'])) continue;
    final bits = row['themes'] as int;
    // One about several of the themes counts only for the first of them. Otherwise it could come twice, and it would be
    // more likely than the others.
    if (group.bit != null && group.bit != asked.firstWhere((bit) => bits >> bit & 1 == 1)) continue;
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
  if (query.themes.isEmpty) {
    return [
      for (final row in file.select(
        'SELECT first, count FROM ratings WHERE rating BETWEEN ? AND ?',
        range,
      ))
        (first: row['first'] as int, count: row['count'] as int, bit: null, cell: null),
    ];
  }
  return [
    for (final theme in query.themes)
      if (themes[theme] case final bit?)
        for (final row in file.select(
          'SELECT cell, first, themed.count FROM themed JOIN ratings ON rating = cell - ?1 '
          'WHERE cell BETWEEN ?1 + ?2 AND ?1 + ?3',
          [bit * 10000, ...range],
        ))
          (
            first: row['first'] as int,
            count: row['count'] as int,
            bit: bit,
            cell: row['cell'] as int,
          ),
  ];
}
