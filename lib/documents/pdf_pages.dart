import 'dart:ffi' hide Size;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:ffi/ffi.dart';
import 'package:pdfium_flutter/pdfium_flutter.dart';
import 'package:rooklab/documents/document.dart';

/// Reads a PDF with PDFium, which is also what Chrome shows them with.
///
/// PDFium can only do one thing at a time, in the whole app. So nothing but the isolate of `openPrinted` may use this.
final class PdfPages implements PageSource {
  PdfPages._(this._pdfium, this._document);

  factory PdfPages.open(String path) {
    final pdfium = pdfiumBindings;
    // Does nothing from the second time on.
    pdfium.FPDF_InitLibrary();
    final document = using(
      (arena) => pdfium.FPDF_LoadDocument(path.toNativeUtf8(allocator: arena).cast(), nullptr),
    );
    if (document == nullptr) {
      throw DocumentException(switch (pdfium.FPDF_GetLastError()) {
        FPDF_ERR_FILE => DocumentProblem.missing,
        FPDF_ERR_PASSWORD => DocumentProblem.hasPassword,
        FPDF_ERR_SECURITY => DocumentProblem.isLocked,
        _ => DocumentProblem.damaged,
      });
    }
    return PdfPages._(pdfium, document);
  }

  final PDFium _pdfium;
  final FPDF_DOCUMENT _document;

  /// More than any book has. Some files are made to keep a reader busy for ever.
  static const _maxPages = 20000;
  static const _maxChapters = 5000;
  static const _maxDepth = 8;
  static const _maxText = 100000;

  /// Asks for a text in UTF-16 that ends with a zero. [read] says how many bytes it has.
  String _text(int Function(Pointer<Void> buffer, int length) read, {int max = 2000}) =>
      using((arena) {
        final length = math.min(read(nullptr, 0), max * 2 + 2);
        if (length <= 2) return '';
        final buffer = arena<Uint16>((length + 1) ~/ 2);
        read(buffer.cast(), length);
        // Something that was cut off leaves the buffer as it is, full of zeros.
        final units = buffer.asTypedList(length ~/ 2);
        return String.fromCharCodes(units.takeWhile((unit) => unit != 0)).trim();
      });

  @override
  late final String? title = switch (using(
    (arena) => _text(
      (buffer, length) => _pdfium.FPDF_GetMetaText(
        _document,
        'Title'.toNativeUtf8(allocator: arena).cast(),
        buffer,
        length,
      ),
    ),
  )) {
    '' => null,
    final title => title,
  };

  @override
  late final List<Size> sizes = using((arena) {
    final size = arena<FS_SIZEF>();
    return [
      for (var i = 0; i < math.min(_pdfium.FPDF_GetPageCount(_document), _maxPages); i++)
        _pdfium.FPDF_GetPageSizeByIndexF(_document, i, size) == 0
            ? soundSize(0, 0)
            : soundSize(size.ref.width, size.ref.height),
    ];
  });

  @override
  late final List<Chapter> chapters = () {
    final found = <Chapter>[];
    // An entry can lead back to an earlier one, by mistake or on purpose.
    final seen = <int>{};
    void addAll(FPDF_BOOKMARK first, int depth) {
      for (
        var entry = first;
        entry != nullptr && found.length < _maxChapters && seen.add(entry.address);
        entry = _pdfium.FPDFBookmark_GetNextSibling(_document, entry)
      ) {
        final title = _text(
          (buffer, length) => _pdfium.FPDFBookmark_GetTitle(entry, buffer, length),
          max: 300,
        );
        final page = _pageOf(entry);
        if (title.isNotEmpty && page != null) found.add((title: title, page: page, depth: depth));
        if (depth < _maxDepth) {
          addAll(_pdfium.FPDFBookmark_GetFirstChild(_document, entry), depth + 1);
        }
      }
    }

    addAll(_pdfium.FPDFBookmark_GetFirstChild(_document, nullptr), 0);
    return found;
  }();

  int? _pageOf(FPDF_BOOKMARK entry) {
    var place = _pdfium.FPDFBookmark_GetDest(_document, entry);
    if (place == nullptr) {
      final action = _pdfium.FPDFBookmark_GetAction(entry);
      if (action != nullptr) place = _pdfium.FPDFAction_GetDest(_document, action);
    }
    if (place == nullptr) return null;
    final index = _pdfium.FPDFDest_GetDestPageIndex(_document, place);
    return index >= 0 && index < sizes.length ? index + 1 : null;
  }

  T _onPage<T>(int page, T Function(FPDF_PAGE page) use) {
    final opened = _pdfium.FPDF_LoadPage(_document, page - 1);
    if (opened == nullptr) throw const DocumentException(DocumentProblem.damaged);
    try {
      return use(opened);
    } finally {
      _pdfium.FPDF_ClosePage(opened);
    }
  }

  @override
  Uint8List draw(int page, {required int width, required int height, required PagePart part}) =>
      _onPage(page, (opened) {
        final length = part.width * part.height * 4;
        final pixels = malloc<Uint8>(length);
        final bitmap = _pdfium.FPDFBitmap_CreateEx(
          part.width,
          part.height,
          FPDFBitmap_BGRA,
          pixels.cast(),
          part.width * 4,
        );
        try {
          if (bitmap == nullptr) throw const DocumentException(DocumentProblem.damaged);
          _pdfium
            // The paper.
            ..FPDFBitmap_FillRect(bitmap, 0, 0, part.width, part.height, 0xFFFFFFFF)
            ..FPDF_RenderPageBitmap(
              bitmap,
              opened,
              -part.left,
              -part.top,
              width,
              height,
              0,
              FPDF_ANNOT | FPDF_REVERSE_BYTE_ORDER,
            );
          return Uint8List.fromList(pixels.asTypedList(length));
        } finally {
          if (bitmap != nullptr) _pdfium.FPDFBitmap_Destroy(bitmap);
          malloc.free(pixels);
        }
      });

  @override
  String textOf(int page) => _onPage(page, (opened) {
    final text = _pdfium.FPDFText_LoadPage(opened);
    if (text == nullptr) return '';
    try {
      final length = math.min(_pdfium.FPDFText_CountChars(text), _maxText);
      if (length <= 0) return '';
      return using((arena) {
        final buffer = arena<Uint16>(length + 1);
        final written = _pdfium.FPDFText_GetText(text, 0, length, buffer.cast());
        return String.fromCharCodes(buffer.asTypedList(math.max(0, written - 1)));
      });
    } finally {
      _pdfium.FPDFText_ClosePage(text);
    }
  });

  @override
  void close() => _pdfium.FPDF_CloseDocument(_document);
}
