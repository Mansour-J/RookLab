import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chess/pgn_file.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/book_table.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/new_id.dart';

/// Takes a file apart, away from the screen. Tests replace it.
final splitBookProvider = Provider<Future<List<NewBookGame>> Function(Uint8List bytes)>(
  (ref) => _splitElsewhere,
);

Future<List<NewBookGame>> _splitElsewhere(Uint8List bytes) => Isolate.run(() => splitBook(bytes));

/// The games in a file, or none if it is something else than a PGN file.
List<NewBookGame> splitBook(Uint8List bytes) {
  final parts = splitPgn(decodePgn(bytes)).toList();
  if (!parts.any((part) => part.tags.isNotEmpty) && !parts.any(_hasMoves)) return const [];
  return [
    for (final (:tags, :pgn) in parts)
      (
        white: _known(tags['White']),
        black: _known(tags['Black']),
        event: _known(tags['Event']),
        date: _known(tags['Date']),
        result: _known(tags['Result']),
        pgn: pgn,
      ),
  ];
}

/// Any text can be split. If nobody has given the games tags, there should at least be moves.
bool _hasMoves(PgnPart part) {
  try {
    return !readBookGame(part.pgn).game.isAtEnd;
  } on GameTextException {
    return false;
  }
}

String? _known(String? value) =>
    value == null || RegExp(r'^[?.*\s]*$').hasMatch(value) ? null : value;

/// The books of the user, with the one that was read last at the top.
final bookShelfProvider = NotifierProvider<BookShelf, List<BookRow>>(BookShelf.new);

class BookShelf extends Notifier<List<BookRow>> {
  BookTable get _table => BookTable(ref.read(databaseProvider));

  @override
  List<BookRow> build() {
    ref.watch(restoredProvider);
    return BookTable(ref.watch(databaseProvider)).readAll();
  }

  void _refresh() => state = _table.readAll();

  /// Puts a file on the shelf, and returns the identifier of the book: that of an earlier one if the same
  /// book is there already, or null if there are no games in the file.
  ///
  /// A file can have a hundred thousand games, so this lets the app draw a frame now and then.
  Future<String?> add(ChosenFile file) async {
    final games = await ref.read(splitBookProvider)(file.bytes);
    if (games.isEmpty) return null;
    final table = _table;
    final earlier = table.find(length: games.length, first: games.first.pgn, last: games.last.pgn);
    if (earlier != null) return earlier;

    table.removeLoose();
    final id = newId();
    for (var i = 0; i < games.length; i += _chunk) {
      table.addGames(id, games.skip(i).take(_chunk).toList(), number: i + 1);
      if (i + _chunk < games.length) await Future<void>.delayed(Duration.zero);
    }
    table.add(id, title: titleOf(file.name), length: games.length, now: DateTime.now());
    _refresh();
    return id;
  }

  static const _chunk = 400;

  void rename(String id, String title) {
    _table.rename(id, title, now: DateTime.now());
    _refresh();
  }

  void setPinned(String id, {required bool isPinned}) {
    _table.setPinned(id, isPinned: isPinned, now: DateTime.now());
    _refresh();
  }

  void delete(String id) {
    _table.delete(id);
    _refresh();
  }

  /// Remembers that the user has opened a game.
  void open(String id, int number, String path) {
    _table.setPlace(id, number, path, now: DateTime.now());
    _refresh();
  }

  void setMarked(String id, int number, {required bool isMarked}) {
    _table.setMarked(id, number, isMarked: isMarked);
    _refresh();
  }
}

/// What to call a book from a file with this name.
String titleOf(String fileName) {
  final name = fileName
      .replaceFirst(RegExp(r'\.(pgn|txt)$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[_\s]+'), ' ')
      .trim();
  return name.isEmpty ? 'PGN' : name;
}

/// The contents of a book.
final bookGamesProvider = Provider.autoDispose.family<List<BookGameRow>, String>((ref, id) {
  ref.watch(bookShelfProvider);
  return BookTable(ref.watch(databaseProvider)).readGames(id);
});
