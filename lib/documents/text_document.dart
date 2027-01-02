import 'dart:typed_data';

import 'package:rooklab/documents/document.dart';

/// A book whose text flows, so that it can have any size. Its pages are parts of about the same length. They are the same
/// on every device and with every size of the text, so that notes stay where they are.
abstract interface class TextDocument implements Document {
  List<Block> blocksOf(int page);

  /// The name of a picture that stands for the book.
  String? get cover;

  /// The file of a picture in the text. Null if it is not there, or too large.
  Uint8List? pictureFile(String name);

  /// The page to which a link in the text leads, or null if it is not in this book.
  int? pageOfLink(String target);
}

/// A part of the text that has lines of its own.
sealed class Block {
  const Block();
}

final class Paragraph extends Block {
  const Paragraph(
    this.words, {
    this.heading = 0,
    this.indent = 0,
    this.marker,
    this.isCentred = false,
    this.hasFixedWidth = false,
  });

  final List<Words> words;

  /// 1 for the largest, and 0 for ordinary text.
  final int heading;

  /// How many lists and quotations it is in.
  final int indent;

  /// What stands in front of an entry of a list.
  final String? marker;

  final bool isCentred;

  /// Whether spaces are as they were written, and all letters as wide as the others.
  final bool hasFixedWidth;

  String get text => [for (final part in words) part.text].join();
}

/// Some words that look the same, or a small picture between them.
typedef Words = ({
  String text,
  bool isBold,
  bool isItalic,

  /// Whether they are smaller and higher, as the number of a note.
  bool isRaised,

  /// See [TextDocument.pageOfLink].
  String? link,

  /// See [TextDocument.pictureFile].
  String? picture,
});

/// A picture on lines of its own. It can be a diagram.
final class PictureBlock extends Block {
  const PictureBlock(this.name, {this.description});

  final String name;
  final String? description;
}

/// A diagram that is written in a font for chess.
final class BoardBlock extends Block {
  const BoardBlock(this.fen);

  /// Only the pieces.
  final String fen;
}

final class TableBlock extends Block {
  const TableBlock(this.rows);

  final List<List<List<Words>>> rows;
}

/// A line between two parts.
final class RuleBlock extends Block {
  const RuleBlock();
}

extension DiagramsInText on List<Block> {
  /// What can be a diagram, in the order in which `Document.picturesOf` has it.
  List<Block> get figures => [
    for (final block in this)
      if (block is PictureBlock || block is BoardBlock) block,
  ];
}
