import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/deleted_rows.dart';
import 'package:sqlite3/sqlite3.dart';

/// A book with pages, as a PDF or something like it.
typedef DocumentRow = ({
  /// The SHA-256 of the file, so that the same file is the same book on every device.
  String id,
  String title,

  /// A name of `DocumentFormat`.
  String format,

  /// How many there are.
  int pages,

  /// How far the user has read, in thousandths of a page: 17500 is the middle of page 17. Null if they have never
  /// opened it.
  int? place,
  bool isPinned,
  DateTime addedAt,
  DateTime? openedAt,
});

/// Where a diagram is. Pages and numbers begin with 1. The number stays the same whatever happens to the others.
typedef DiagramPlace = ({String document, int page, int number});

/// A diagram in a book.
typedef DiagramRow = ({
  DiagramPlace place,

  /// See `Diagram.corners`.
  String corners,

  /// As it was read or corrected, so it need not be a legal position. Empty if the user says that this is no diagram.
  String fen,
  double certainty,
  bool isCorrected,
  String? note,
});

/// What was found on a page.
typedef NewDiagram = ({String corners, String fen, double certainty});

/// The books with pages in the database, and the diagrams in them.
class DocumentTable {
  DocumentTable(this._database);

  final Database _database;

  static const _onShelf = 'document_id IN (SELECT id FROM documents WHERE is_deleted = 0)';

  /// The one that was read last comes first.
  List<DocumentRow> readAll() => [
    for (final row in _database.select(
      'SELECT * FROM documents WHERE is_deleted = 0 ORDER BY ifnull(opened_at, added_at) DESC, rowid DESC',
    ))
      _read(row),
  ];

  static DocumentRow _read(Row row) => (
    id: row['id'] as String,
    title: row['title'] as String,
    format: row['format'] as String,
    pages: row['pages'] as int,
    place: row['place'] as int?,
    isPinned: row['is_pinned'] == 1,
    addedAt: DateTime.fromMillisecondsSinceEpoch(row['added_at'] as int),
    openedAt: switch (row['opened_at']) {
      final int time => DateTime.fromMillisecondsSinceEpoch(time),
      _ => null,
    },
  );

  /// Puts a book on the shelf. One that was there before is as it was then, except that it has no diagrams if the user
  /// had removed it.
  void add({
    required String id,
    required String title,
    required String format,
    required int pages,
    required DateTime now,
  }) => _database.execute(
    'INSERT INTO documents (id, title, format, pages, added_at, changed_at) VALUES (?1, ?2, ?3, ?4, ?5, ?5) '
    'ON CONFLICT (id) DO UPDATE SET pages = ?4, is_deleted = 0, changed_at = ?5',
    [id, title, format, pages, now.millisecondsSinceEpoch],
  );

  void rename(String id, String title, {required DateTime now}) =>
      _set(id, 'title', title, now: now);

  void setPinned(String id, {required bool isPinned, required DateTime now}) =>
      _set(id, 'is_pinned', isPinned ? 1 : 0, now: now);

  /// Remembers that the user is at [place].
  void setPlace(String id, int place, {required DateTime now}) => _database.execute(
    'UPDATE documents SET place = ?1, opened_at = ?2, changed_at = ?2 WHERE id = ?3',
    [place, now.millisecondsSinceEpoch, id],
  );

  void _set(String id, String column, Object value, {required DateTime now}) => _database.execute(
    'UPDATE documents SET $column = ?, changed_at = ? WHERE id = ?',
    [value, now.millisecondsSinceEpoch, id],
  );

  /// Takes a book off the shelf, with everything that was found in it, and returns how to put it back. It stays known
  /// that it was removed, so that an older backup does not bring it back.
  void Function() delete(String id, {required DateTime now}) => _database.inTransaction(() {
    final restore = [
      deleteRows(_database, 'diagrams', 'document_id = ?', [id]),
      deleteRows(_database, 'document_pages', 'document_id = ?', [id]),
    ];
    _set(id, 'is_deleted', 1, now: now);
    return () => _database.inTransaction(() {
      for (final restore in restore) {
        restore();
      }
      _set(id, 'is_deleted', 0, now: now);
    });
  });

  /// The pages on which the [eyes] of this version have looked for diagrams.
  Set<int> searchedPages(String id, {required int eyes}) => {
    for (final row in _database.select(
      'SELECT page FROM document_pages WHERE document_id = ? AND eyes >= ?',
      [id, eyes],
    ))
      row['page'] as int,
  };

  /// Remembers that the [eyes] have looked at a page, and what has changed on it.
  void savePage(
    String id,
    int page, {
    required int eyes,
    required Map<int, NewDiagram> diagrams,
    required Set<int> removed,
    required DateTime now,
  }) => _database.inTransaction(() {
    for (final number in removed) {
      _database.execute('DELETE FROM diagrams WHERE document_id = ? AND page = ? AND number = ?', [
        id,
        page,
        number,
      ]);
    }
    for (final MapEntry(key: number, value: diagram) in diagrams.entries) {
      _save((document: id, page: page, number: number), diagram, isCorrected: false, now: now);
    }
    _database.execute(
      'INSERT OR REPLACE INTO document_pages (document_id, page, eyes) VALUES (?, ?, ?)',
      [id, page, eyes],
    );
  });

  /// Keeps what the user says about a diagram.
  void correct(DiagramPlace place, NewDiagram diagram, {required DateTime now}) =>
      _save(place, diagram, isCorrected: true, now: now);

  /// The note stays as it is.
  void _save(
    DiagramPlace place,
    NewDiagram diagram, {
    required bool isCorrected,
    required DateTime now,
  }) => _database.execute(
    'INSERT INTO diagrams (document_id, page, number, corners, fen, certainty, is_corrected, changed_at) '
    'VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8) '
    'ON CONFLICT (document_id, page, number) DO UPDATE SET corners = ?4, fen = ?5, certainty = ?6, '
    'is_corrected = ?7, changed_at = ?8',
    [
      place.document,
      place.page,
      place.number,
      diagram.corners,
      diagram.fen,
      diagram.certainty,
      isCorrected ? 1 : 0,
      now.millisecondsSinceEpoch,
    ],
  );

  /// Remembers that there is no diagram at this [place], and returns how to take that back.
  void Function() disown(DiagramPlace place, {required DateTime now}) {
    final restore = deleteRows(
      _database,
      'diagrams',
      'document_id = ? AND page = ? AND number = ?',
      [place.document, place.page, place.number],
    );
    // The place stays, so that better eyes do not find it again.
    restore();
    _database.execute(
      "UPDATE diagrams SET fen = '', is_corrected = 1, note = NULL, changed_at = ? "
      'WHERE document_id = ? AND page = ? AND number = ?',
      [now.millisecondsSinceEpoch, place.document, place.page, place.number],
    );
    return restore;
  }

  void setNote(DiagramPlace place, String? note, {required DateTime now}) => _database.execute(
    'UPDATE diagrams SET note = ?, changed_at = ? WHERE document_id = ? AND page = ? AND number = ?',
    [note, now.millisecondsSinceEpoch, place.document, place.page, place.number],
  );

  /// The diagrams of a [page] or a book, or of all books that are on the shelf, in the order of their pages.
  List<DiagramRow> readDiagrams({String? document, int? page}) => [
    for (final row in _database.select(
      'SELECT document_id, page, number, corners, fen, certainty, is_corrected, note FROM diagrams '
      'WHERE ${document == null ? _onShelf : 'document_id = ?'} ${page == null ? '' : 'AND page = ?'} '
      'ORDER BY document_id, page, number',
      [?document, ?page],
    ))
      (
        place: (
          document: row['document_id'] as String,
          page: row['page'] as int,
          number: row['number'] as int,
        ),
        corners: row['corners'] as String,
        fen: row['fen'] as String,
        certainty: (row['certainty'] as num).toDouble(),
        isCorrected: row['is_corrected'] == 1,
        note: row['note'] as String?,
      ),
  ];
}
