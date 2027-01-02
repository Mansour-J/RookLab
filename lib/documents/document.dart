import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:rooklab/scanner/picture.dart';

/// The kinds of files that can be read as a book with pages.
enum DocumentFormat {
  pdf,
  epub,
  djvu;

  /// How many bytes [of] wants to see.
  static const startLength = 1024;

  /// What a file is that begins with [start], or null if it is something else. Its name says nothing: people rename
  /// files.
  static DocumentFormat? of(Uint8List start) {
    final text = String.fromCharCodes(start.take(startLength));
    if (text.startsWith('AT&TFORM')) return djvu;
    // Any zip file begins like this. Whether there is a book in it shows when it is opened.
    if (text.startsWith('PK\x03\x04')) return epub;
    // Some programs put something in front of it, which readers have to accept.
    return text.contains('%PDF-') ? pdf : null;
  }
}

/// Why a document cannot be read.
enum DocumentProblem {
  damaged,
  hasPassword,

  /// A shop has locked it, so that only its own programs can read it.
  isLocked,

  /// The file is not where it should be, say because only its notes came back with a backup.
  missing,
}

final class DocumentException implements Exception {
  const DocumentException(this.problem, [this.cause]);

  final DocumentProblem problem;

  /// For whoever looks for a mistake in RookLab.
  final Object? cause;

  @override
  String toString() => 'DocumentException: ${problem.name}${cause == null ? '' : ' ($cause)'}';
}

/// An entry in the contents of a book.
typedef Chapter = ({
  String title,

  /// The first page is 1.
  int page,

  /// 0 for those that are not part of another one.
  int depth,
});

/// A part of a page, in pixels.
typedef PagePart = ({int left, int top, int width, int height});

/// A book that is open. All pages are numbered from 1.
abstract interface class Document {
  /// What the file says that it is called. That can be anything.
  String? get title;

  int get length;

  List<Chapter> get chapters;

  /// What can have diagrams in it, in the order in which one reads it: the page itself if it is printed, and otherwise
  /// the pictures in the text. Null for what cannot be drawn.
  Stream<Picture?> picturesOf(int page);

  /// Nothing else may be asked after that. What was asked before ends first.
  Future<void> close();
}

/// A book whose pages look as they were printed.
abstract interface class PrintedDocument implements Document {
  /// How large a page is, in points. Only the shape matters.
  Size sizeOf(int page);

  /// Draws a [page] that is [width] pixels wide and [height] high, or only a [part] of that. The pixels are in the order
  /// of `Picture`.
  ///
  /// What the user waits for is drawn first. [isWanted] is asked when it is the turn of this page. If nobody wants it any
  /// more, or if it cannot be drawn, the answer is null.
  Future<Uint8List?> draw(
    int page, {
    required int width,
    required int height,
    PagePart? part,
    bool isInBackground = false,
    bool Function()? isWanted,
  });

  /// What is written on a page. Empty if it is only a picture.
  Future<String> textOf(int page);
}

/// What can draw the pages of a file. It works in an isolate of its own, where nobody has to wait for it. See
/// `openPrinted`.
abstract interface class PageSource {
  String? get title;

  /// One for each page.
  List<Size> get sizes;

  List<Chapter> get chapters;

  Uint8List draw(int page, {required int width, required int height, required PagePart part});

  String textOf(int page);

  void close();
}

/// The shape of a page that says nothing useful about it. Files can claim anything.
Size soundSize(double width, double height) {
  const letter = Size(612, 792);
  if (!width.isFinite || !height.isFinite || width < 1 || height < 1) return letter;
  // Longer than a roll of paper, a page would take for ever to scroll through.
  return width > height * 20 || height > width * 20 ? letter : Size(width, height);
}
