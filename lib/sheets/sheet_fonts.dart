import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart' show TtfParser;

/// The fonts on a sheet, and how wide texts are in them. They become part of the PDF.
final class SheetFonts {
  SheetFonts({required this.letters, required this.figurines});

  static Future<SheetFonts> load() async {
    final (letters, figurines) = await (
      rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext-Variable.ttf'),
      rootBundle.load('assets/fonts/RookLabFigurines.ttf'),
    ).wait;
    return SheetFonts(letters: TtfParser(letters), figurines: TtfParser(figurines));
  }

  final TtfParser letters;

  /// The pieces in the notation.
  final TtfParser figurines;

  /// Words with signs that our fonts do not have, such as a name in Chinese, as the system writes them.
  final drawn = <String, DrawnWord>{};

  /// Words that have to be [drawn] before their width is known.
  final missing = <String>{};

  /// How wide [word] is, if its letters are [size] high.
  double widthOf(String word, double size) {
    final runs = runsOf(word);
    if (runs == null) {
      final picture = drawn[word];
      if (picture == null) missing.add(word);
      return (picture?.width ?? word.length) * size;
    }
    var width = 0.0;
    for (final (:text, :font) in runs) {
      for (final rune in text.runes) {
        width += font.glyphInfoMap[font.charToGlyphIndexMap[rune]]?.advanceWidth ?? 0;
      }
    }
    return width * size;
  }

  /// The parts of a [word] that are written in one font, or null if a sign is in none of them.
  List<FontRun>? runsOf(String word) {
    final runs = <FontRun>[];
    for (final rune in word.runes) {
      final font = [letters, figurines].where((it) => _has(it, rune)).firstOrNull;
      if (font == null) return null;
      final sign = String.fromCharCode(rune);
      if (runs.lastOrNull case (:final text, font: final last) when identical(last, font)) {
        runs.last = (text: text + sign, font: font);
      } else {
        runs.add((text: sign, font: font));
      }
    }
    return runs;
  }

  /// An accent that is a sign of its own needs more than its font to get to its place.
  static bool _has(TtfParser font, int rune) =>
      font.charToGlyphIndexMap.containsKey(rune) && (rune < 0x300 || rune > 0x36f);

  /// Lets the system write all words that are [missing].
  Future<void> draw() async {
    for (final word in missing) {
      drawn[word] = await DrawnWord.of(word);
    }
    missing.clear();
  }
}

typedef FontRun = ({String text, TtfParser font});

/// A word as a picture. Its measures are in parts of the size of its letters.
final class DrawnWord {
  const DrawnWord._({
    required this.width,
    required this.height,
    required this.ascent,
    required this.pixelWidth,
    required this.pixelHeight,
    required this.pixels,
  });

  final double width;
  final double height;

  /// How far it goes above the line that the letters stand on.
  final double ascent;

  final int pixelWidth;
  final int pixelHeight;

  /// Red, green, blue and opacity.
  final Uint8List pixels;

  /// Enough for letters of 12 points at 600 dots per inch.
  static const _pixels = 100.0;

  static Future<DrawnWord> of(String word) async {
    final painter = TextPainter(
      text: TextSpan(
        text: word,
        style: const TextStyle(color: Color(0xFF000000), fontSize: _pixels),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), Offset.zero);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      painter.width.ceil().clamp(1, 8192),
      painter.height.ceil().clamp(1, 8192),
    );
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      return DrawnWord._(
        width: painter.width / _pixels,
        height: painter.height / _pixels,
        ascent: painter.computeDistanceToActualBaseline(TextBaseline.alphabetic) / _pixels,
        pixelWidth: image.width,
        pixelHeight: image.height,
        pixels: bytes!.buffer.asUint8List(),
      );
    } finally {
      image.dispose();
      picture.dispose();
      painter.dispose();
    }
  }
}
