import 'dart:convert';
import 'dart:io' show FileSystemException;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import 'package:crypto/crypto.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/document_files.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/documents/text_document.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/storage/files.dart';

/// A board that is printed in a [FakeBook].
typedef PrintedBoard = ({String fen, Rect area, Side bottom, double certainty});

PrintedBoard printedBoard(
  String fen, {
  Rect area = const Rect.fromLTWH(0.3, 0.2, 0.4, 0.3),
  Side bottom = Side.white,
  double certainty = 0.95,
}) => (fen: fen, area: area, bottom: bottom, certainty: certainty);

/// A book that is there at once, unlike a real file, and knows itself what is on its diagrams.
abstract class AnyFakeBook implements Document {
  bool isClosed = false;

  @override
  Future<void> close() async => isClosed = true;

  Future<List<FoundBoard>> find(Picture picture);
}

/// Pages that were printed. They are white, and only the [find] knows what is on them.
class FakeBook extends AnyFakeBook implements PrintedDocument {
  FakeBook({
    this.title = 'Endings for everyone',
    this.length = 12,
    this.chapters = const [],
    this.boards = const {},
    this.size = const Size(400, 600),
    this.hasPictures = false,
  });

  @override
  final String? title;
  @override
  final int length;
  @override
  final List<Chapter> chapters;

  /// What is on which page.
  Map<int, List<PrintedBoard>> boards;
  final Size size;

  /// Whether the pages can be drawn. Making a picture takes real time, which stands still in most tests.
  final bool hasPictures;

  /// The pages that were looked at, in this order.
  final searched = <int>[];

  /// What is drawn, with the width of the whole page.
  final drawn = <({int page, int width, PagePart? part})>[];

  @override
  Size sizeOf(int page) => size;

  @override
  Future<Uint8List?> draw(
    int page, {
    required int width,
    required int height,
    PagePart? part,
    bool isInBackground = false,
    bool Function()? isWanted,
  }) async {
    if (isClosed || !(isWanted?.call() ?? true)) return null;
    drawn.add((page: page, width: width, part: part));
    if (!hasPictures) return null;
    final wanted = part ?? (left: 0, top: 0, width: width, height: height);
    return Uint8List(wanted.width * wanted.height * 4)
      ..fillRange(0, wanted.width * wanted.height * 4, 255);
  }

  /// The first point says which page it is.
  @override
  Stream<Picture?> picturesOf(int page) async* {
    final pixels = Uint8List(40 * 60 * 4)..[0] = page;
    yield Picture(width: 40, height: 60, pixels: pixels);
  }

  @override
  Future<String> textOf(int page) async => 'The words of page $page';

  @override
  Future<List<FoundBoard>> find(Picture picture) async {
    final page = picture.pixels[0];
    searched.add(page);
    return [for (final board in boards[page] ?? const <PrintedBoard>[]) _seen(board, picture)];
  }

  static FoundBoard _seen(PrintedBoard printed, Picture picture) {
    final (:fen, :area, :bottom, :certainty) = printed;
    final board = Setup.parseFen(fen).board;
    return FoundBoard(
      corners: [
        for (final corner in [area.topLeft, area.topRight, area.bottomRight, area.bottomLeft])
          Offset(corner.dx * picture.width, corner.dy * picture.height),
      ],
      squares: [
        for (final square in Square.values)
          (piece: board.pieceAt(square), certainty: certainty, isMarked: false),
      ],
      bottom: bottom,
      turn: Setup.parseFen(fen).turn,
    );
  }
}

/// A book whose text flows. Its [pictures] are white, and [boards] says what is on them.
class FakeTextBook extends AnyFakeBook implements TextDocument {
  FakeTextBook(
    this.pages, {
    this.title = 'Openings in plain words',
    this.chapters = const [],
    this.links = const {},
    this.pictures = const {},
    this.boards = const {},
  });

  final List<List<Block>> pages;
  @override
  final String title;
  @override
  final List<Chapter> chapters;
  final Map<String, int> links;
  final Map<String, Uint8List> pictures;
  final Map<String, String> boards;

  @override
  int get length => pages.length;

  /// A name without a picture, because reading one takes real time, which stands still in most tests.
  @override
  String get cover => 'cover.png';

  @override
  List<Block> blocksOf(int page) => pages[page - 1];

  @override
  Uint8List? pictureFile(String name) => pictures[name];

  @override
  int? pageOfLink(String target) => links[target];

  /// The first point says which picture it is.
  @override
  Stream<Picture?> picturesOf(int page) async* {
    for (final figure in blocksOf(page).figures) {
      final index = figure is PictureBlock ? pictures.keys.toList().indexOf(figure.name) : -1;
      yield index < 0
          ? null
          : Picture(width: 20, height: 20, pixels: Uint8List(20 * 20 * 4)..[0] = index);
    }
  }

  @override
  Future<List<FoundBoard>> find(Picture picture) async => [
    if (boards[pictures.keys.elementAt(picture.pixels[0])] case final fen?)
      FakeBook._seen(printedBoard(fen, area: const Rect.fromLTWH(0, 0, 1, 1)), picture),
  ];
}

/// The folder with the books, in memory.
class FakeDocumentFiles implements DocumentFiles {
  final files = <String, DocumentFormat>{};
  final covers = <String, Uint8List>{};

  @override
  Future<({String id, DocumentFormat format})?> take(Stream<List<int>> content) async {
    final bytes = Uint8List.fromList([await for (final part in content) ...part]);
    final format = DocumentFormat.of(bytes);
    if (format == null) return null;
    final id = '${sha256.convert(bytes)}';
    files[id] = format;
    return (id: id, format: format);
  }

  @override
  Future<String> pathOf(String id, DocumentFormat format) async => '$id.${format.name}';

  @override
  Future<void> saveCover(String id, Uint8List png) async => covers[id] = png;

  @override
  Future<Uint8List?> readCover(String id) async => covers[id];

  @override
  Future<void> remove(String id, DocumentFormat format) async => files.remove(id);

  @override
  Future<Set<String>> findAll() async => files.keys.toSet();

  @override
  Future<void> removeOthers(Set<String> known) async =>
      files.removeWhere((id, _) => !known.contains(id));
}

/// Books that the user can choose, as files with these names. What is in such a file only says which book it is.
class FakeLibrary {
  FakeLibrary(this.books);

  final Map<String, AnyFakeBook> books;
  final files = FakeDocumentFiles();

  /// What the user chooses next.
  late List<String> chosen = books.keys.toList();

  /// Instead of a book, for a file with this name.
  final problems = <String, DocumentProblem>{};

  static Uint8List _contentOf(String name) => utf8.encode(switch (name.split('.').last) {
    'epub' => 'PK\x03\x04$name',
    'txt' => 'Dear $name',
    _ => '%PDF-$name',
  });

  /// A file that cannot be read any more, because the card with it was taken out.
  static const lost = 'lost.pdf';

  static ChosenBook fileOf(String name) => (
    name: name,
    open: () => name == lost
        ? Stream.error(const FileSystemException('There is no such file'))
        : Stream.value(_contentOf(name)),
  );

  static String idOf(String name) => '${sha256.convert(_contentOf(name))}';

  late final overrides = <Override>[
    documentFilesProvider.overrideWithValue(files),
    chooseBooksProvider.overrideWithValue(() async => chosen.map(fileOf).toList()),
    documentOpenerProvider.overrideWithValue((path, format) async {
      for (final MapEntry(key: name, value: book) in books.entries) {
        if (!path.startsWith(idOf(name))) continue;
        final problem = problems[name];
        book.isClosed = problem != null;
        if (problem != null) throw DocumentException(problem);
        return book;
      }
      throw const DocumentException(DocumentProblem.damaged);
    }),
    findBoardsProvider.overrideWithValue((picture) => _open.find(picture)),
  ];

  /// The book that is open.
  AnyFakeBook get _open => books.values.firstWhere((book) => !book.isClosed);
}

/// Other eyes than those of the book.
Override findBoardsOf(FindBoards find) => findBoardsProvider.overrideWithValue(find);
