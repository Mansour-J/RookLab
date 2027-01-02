import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show FutureProviderFamily;
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/document_files.dart';
import 'package:rooklab/documents/epub/epub_document.dart';
import 'package:rooklab/documents/printed_document.dart';
import 'package:rooklab/documents/text_document.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/document_table.dart';
import 'package:rooklab/storage/files.dart';

/// Opens the file of a book. Tests replace it.
final documentOpenerProvider =
    Provider<Future<Document> Function(String path, DocumentFormat format)>((ref) => openDocument);

Future<Document> openDocument(String path, DocumentFormat format) => switch (format) {
  DocumentFormat.pdf || DocumentFormat.djvu => openPrinted(path, format),
  DocumentFormat.epub => openEpub(path),
};

/// The books with pages that are on the shelf, the one that was read last at the top.
final documentsProvider = NotifierProvider<Documents, List<DocumentRow>>(Documents.new);

class Documents extends Notifier<List<DocumentRow>> {
  DocumentTable get _table => DocumentTable(ref.read(databaseProvider));
  DocumentFiles get _files => ref.read(documentFilesProvider);

  /// Whether the files of books that were removed are gone. Until the app is closed, the user can change their mind.
  bool _isTidy = false;

  @override
  List<DocumentRow> build() {
    ref.watch(restoredProvider);
    final table = DocumentTable(ref.watch(databaseProvider));
    // The user may close the app at once.
    ref.onDispose(() {
      _save?.cancel();
      _save = null;
      _savePlace(table);
    });
    final rows = table.readAll();
    if (!_isTidy) {
      _isTidy = true;
      unawaited(_files.removeOthers({for (final row in rows) row.id}).catchError((_) {}));
    }
    return rows;
  }

  void _refresh() => state = _table.readAll();

  /// Copies a file to the shelf. Null if it is no book with pages, and a [DocumentException] if it is one that cannot be
  /// read. A book that was there before comes back with its notes.
  Future<({String id, bool isNew})?> add(ChosenBook file) async {
    final taken = await _files.take(file.open());
    if (taken == null) return null;
    final (:id, :format) = taken;
    final isNew = !state.any((row) => row.id == id);
    final path = await _files.pathOf(id, format);
    final Document document;
    try {
      document = await ref.read(documentOpenerProvider)(path, format);
    } on DocumentException {
      if (isNew) await _files.remove(id, format);
      rethrow;
    }
    try {
      await _makeCover(id, document);
      _table.add(
        id: id,
        title: titleFor(document.title, file.name),
        format: format.name,
        pages: document.length,
        now: clock.now(),
      );
    } finally {
      await document.close();
    }
    _refresh();
    ref.invalidate(presentDocumentsProvider);
    return (id: id, isNew: isNew);
  }

  /// A book without a picture is no reason to have no book.
  Future<void> _makeCover(String id, Document document) async {
    try {
      if (await drawCover(document) case final png?) await _files.saveCover(id, png);
    } on Exception {
      return;
    }
  }

  void rename(String id, String title) {
    _table.rename(id, title, now: clock.now());
    _refresh();
  }

  void setPinned(String id, {required bool isPinned}) {
    _table.setPinned(id, isPinned: isPinned, now: clock.now());
    _refresh();
  }

  /// What is still to be written, because the user is moving on all the time.
  ({String id, int place})? _unsaved;
  Timer? _save;

  /// Remembers how far the user is. See [DocumentRow].
  void setPlace(String id, int place) {
    _unsaved = (id: id, place: place);
    _save ??= Timer(const Duration(milliseconds: 600), () {
      _save = null;
      _savePlace(_table);
      _refresh();
    });
  }

  void _savePlace(DocumentTable table) {
    if (_unsaved case (:final id, :final place)?) table.setPlace(id, place, now: clock.now());
    _unsaved = null;
  }

  /// Returns how to put it back. The file stays until the app is started again.
  void Function() delete(String id) {
    final restore = _table.delete(id, now: clock.now());
    _refresh();
    return () {
      restore();
      _refresh();
    };
  }
}

/// The identifiers of the books whose files are there. A backup brings only the notes.
final presentDocumentsProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(restoredProvider);
  return ref.watch(documentFilesProvider).findAll();
});

/// The first page of a book as a small picture.
final FutureProviderFamily<Uint8List?, String> coverProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>((ref, id) {
      // It is there again once the file is.
      ref.watch(presentDocumentsProvider);
      return ref.watch(documentFilesProvider).readCover(id);
    }, retry: (_, _) => null);

/// The book with this identifier, or null if it is not on the shelf.
final documentRowProvider = Provider.autoDispose.family<DocumentRow?, String>(
  (ref, id) =>
      ref.watch(documentsProvider.select((rows) => rows.where((row) => row.id == id).firstOrNull)),
);

/// The open file of a book on the shelf. It is closed when nobody watches it any more.
final openDocumentProvider = FutureProvider.autoDispose.family<Document, String>((ref, id) async {
  final format = ref.watch(documentRowProvider(id).select((row) => row?.format));
  final isHere = await ref.watch(
    presentDocumentsProvider.selectAsync((present) => present.contains(id)),
  );
  if (format == null || !isHere) throw const DocumentException(DocumentProblem.missing);
  final kind = DocumentFormat.values.byName(format);
  var isGone = false;
  Document? document;
  ref.onDispose(() {
    isGone = true;
    unawaited(document?.close());
  });
  final path = await ref.watch(documentFilesProvider).pathOf(id, kind);
  final opened = await ref.read(documentOpenerProvider)(path, kind);
  // The user can leave before it is open.
  if (isGone) unawaited(opened.close());
  return document = opened;
}, retry: (_, _) => null);

/// What to call a book that says that it has this [title], from a file with this name. Many files have a title that no
/// person has written, such as "Microsoft Word - book2.doc".
String titleFor(String? title, String fileName) {
  final own = title?.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
  final isWritten =
      own.length > 3 &&
      !RegExp(
        r'^(untitled|microsoft|unknown|document\d*$)|\.\w{2,5}$|[_\\/]',
        caseSensitive: false,
      ).hasMatch(own);
  if (isWritten) return own;
  final name = fileName
      .replaceFirst(RegExp(r'\.\w{2,5}$'), '')
      .replaceAll(RegExp(r'[_\s]+'), ' ')
      .trim();
  return name.isEmpty ? (own.isEmpty ? '?' : own) : name;
}

/// The first page as a small picture, or the one that the book has for that. Null if there is none.
Future<Uint8List?> drawCover(Document document) async {
  const longest = 480;
  final Picture? picture;
  switch (document) {
    case final PrintedDocument printed:
      final (:width, :height) = pixelsFor(printed.sizeOf(1), longest: longest.toDouble());
      final pixels = await printed.draw(1, width: width, height: height);
      picture = pixels == null ? null : Picture(width: width, height: height, pixels: pixels);
    case final TextDocument text:
      final first = text.blocksOf(1).whereType<PictureBlock>().firstOrNull?.name;
      final file = switch (text.cover ?? first) {
        final name? => text.pictureFile(name),
        null => null,
      };
      picture = file == null ? null : await Picture.read(file, longest: longest);
    default:
      return null;
  }
  if (picture == null) return null;
  final image = await imageOf(picture.pixels, picture.width, picture.height);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return png?.buffer.asUint8List();
}

/// What can be painted, from the pixels of a page.
Future<ui.Image> imageOf(Uint8List pixels, int width, int height) {
  final image = Completer<ui.Image>();
  ui.decodeImageFromPixels(pixels, width, height, ui.PixelFormat.rgba8888, image.complete);
  return image.future;
}

/// The place in thousandths of a page, as it is kept. [page] is a page and the part of it that is above the window:
/// 17.5 is the middle of page 17.
int placeOf(double page) => (page * 1000).round();

/// The page of a place, which can be from a file with more pages.
double pageOf(int? place, {required int length}) =>
    math.max(1, math.min((place ?? 1000) / 1000, length.toDouble() + 0.999));
