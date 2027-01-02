import 'dart:async';
import 'dart:ui' show Offset;

import 'package:clock/clock.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/documents/reading_order.dart';
import 'package:rooklab/documents/text_document.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/document_table.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// The diagrams of a book by their page, without those that the user says are none.
final diagramsOnPagesProvider = NotifierProvider.autoDispose
    .family<DiagramsOnPages, Map<int, List<Diagram>>, String>(DiagramsOnPages.new);

class DiagramsOnPages extends Notifier<Map<int, List<Diagram>>> {
  DiagramsOnPages(this._document);

  final String _document;

  DocumentTable get _table => DocumentTable(ref.read(databaseProvider));

  @override
  Map<int, List<Diagram>> build() {
    ref.watch(restoredProvider);
    final diagrams = <int, List<Diagram>>{};
    for (final row in DocumentTable(
      ref.watch(databaseProvider),
    ).readDiagrams(document: _document)) {
      if (row.fen.isNotEmpty) (diagrams[row.place.page] ??= []).add(Diagram(row));
    }
    return diagrams;
  }

  void _refresh(int page) => state = {
    ...state,
    page: [
      for (final row in _table.readDiagrams(document: _document, page: page))
        if (row.fen.isNotEmpty) Diagram(row),
    ],
  };

  /// Keeps what the eyes have [found] on a page.
  void savePage(int page, List<NewDiagram> found) {
    final earlier = _table.readDiagrams(document: _document, page: page).map(Diagram.new).toList();
    final (:diagrams, :removed) = updateDiagrams(earlier, found);
    _table.savePage(
      _document,
      page,
      eyes: eyesVersion,
      diagrams: diagrams,
      removed: removed,
      now: clock.now(),
    );
    if (earlier.isNotEmpty || diagrams.isNotEmpty) _refresh(page);
  }

  /// Keeps what the user says is on a diagram. With another side at the [bottom], it was seen the wrong way round.
  void correct(Diagram diagram, {required String fen, required Side bottom}) {
    final Diagram(:corners, :place, :picture) = diagram;
    final asPrinted = diagram.bottom == Side.white ? corners : _opposite(corners);
    _table.correct(place, (
      corners: writeCorners(asPrinted, bottom: bottom, picture: picture),
      fen: fen,
      certainty: 1,
    ), now: clock.now());
    _refresh(place.page);
  }

  /// Takes away something that is no diagram, and returns how to bring it back.
  void Function() remove(Diagram diagram) {
    final restore = _table.disown(diagram.place, now: clock.now());
    _refresh(diagram.place.page);
    return () {
      restore();
      if (ref.mounted) _refresh(diagram.place.page);
    };
  }

  void setNote(Diagram diagram, String note) {
    final text = note.trim();
    _table.setNote(diagram.place, text.isEmpty ? null : text, now: clock.now());
    _refresh(diagram.place.page);
  }
}

List<Offset> _opposite(List<Offset> corners) => [...corners.skip(2), ...corners.take(2)];

/// Whether RookLab looks for diagrams while the user reads.
final findsDiagramsProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.findsDiagrams,
    choices: const {'on': true, 'off': false},
    fallback: true,
  ),
);

/// How many pages of a book were looked at.
typedef FinderProgress = ({int done, int total});

/// Looks for diagrams while somebody watches this, page by page. Those that were looked at once are done.
final diagramFinderProvider = NotifierProvider.autoDispose
    .family<DiagramFinder, FinderProgress, String>(DiagramFinder.new);

class DiagramFinder extends Notifier<FinderProgress> {
  DiagramFinder(this._id);

  final String _id;

  final _done = <int>{};
  int _length = 0;
  ({int first, int last}) _inSight = (first: 1, last: 1);

  /// Which search is going on. There is another one after a pause.
  Object? _search;

  @override
  FinderProgress build() {
    final document = ref.watch(openDocumentProvider(_id)).value;
    _length = document?.length ?? 0;
    _done
      ..clear()
      ..addAll(DocumentTable(ref.watch(databaseProvider)).searchedPages(_id, eyes: eyesVersion));
    final search = _search = Object();
    ref.onDispose(() => _search = null);
    if (document != null && ref.watch(findsDiagramsProvider)) {
      // Not before the first page is on the screen.
      unawaited(Future(() => _run(document, search)));
    }
    return _progress;
  }

  FinderProgress get _progress => (done: _done.length, total: _length);

  /// The pages that the user sees are looked at before all others.
  void onInSight({required int first, required int last}) => _inSight = (first: first, last: last);

  int? _next() {
    final (:first, :last) = _inSight;
    for (final page in [
      for (var page = first; page <= last; page++) page,
      // People go on more often than back.
      for (var page = last + 1; page <= _length; page++) page,
      for (var page = first - 1; page > 0; page--) page,
    ]) {
      if (page <= _length && !_done.contains(page)) return page;
    }
    return null;
  }

  Future<void> _run(Document document, Object search) async {
    while (identical(search, _search)) {
      final page = _next();
      if (page == null) return;
      List<NewDiagram>? found;
      try {
        found = await _look(document, page);
      } on Object catch (error, stackTrace) {
        // The next start of the app tries it again.
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'RookLab',
            context: ErrorDescription('while looking for diagrams'),
          ),
        );
      }
      if (!identical(search, _search)) return;
      if (found != null) ref.read(diagramsOnPagesProvider(_id).notifier).savePage(page, found);
      _done.add(page);
      state = _progress;
    }
  }

  Future<List<NewDiagram>> _look(Document document, int page) async {
    final find = ref.read(findBoardsProvider);
    final found = <NewDiagram>[];
    var number = 0;
    await for (final picture in document.picturesOf(page)) {
      if (picture != null) {
        for (final board in inReadingOrder(await find(picture), picture)) {
          found.add(diagramOf(board, picture, number: number));
        }
      }
      number++;
    }
    // These are written in letters, and need no eyes.
    if (document is TextDocument) {
      for (final (number, figure) in document.blocksOf(page).figures.indexed) {
        if (figure is BoardBlock) found.add(writtenDiagram(figure.fen, number: number));
      }
    }
    return found;
  }
}

/// Whether a [diagram] was seen by the eyes. Some books have them in letters, and there is nothing to look at again.
bool isPictured(Document document, Diagram diagram) =>
    document is! TextDocument ||
    document.blocksOf(diagram.place.page).figures.elementAtOrNull(diagram.picture) is PictureBlock;

/// What the eyes see where a [diagram] is, with how sure they are of each square, and the picture that it is in. Null if
/// that cannot be drawn.
Future<({Picture picture, FoundBoard found})?> lookAgain(
  Document document,
  Diagram diagram,
  FindBoards find,
) async {
  final picture = await document.picturesOf(diagram.place.page).elementAt(diagram.picture);
  if (picture == null) return null;
  final known = diagram.inPicture(picture);
  if (diagram.isCorrected) return (picture: picture, found: known);
  for (final found in await find(picture)) {
    final centre = (found.corners[0] + found.corners[2]) / 2;
    final isSame = diagram.area.contains(
      Offset(centre.dx / picture.width, centre.dy / picture.height),
    );
    if (isSame) return (picture: picture, found: found);
  }
  return (picture: picture, found: known);
}
