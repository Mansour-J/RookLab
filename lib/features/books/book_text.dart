import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';

/// A paragraph of a book.
final class BookParagraph {
  const BookParagraph(this.parts, {required this.depth});

  final List<BookPart> parts;

  /// 0 for the main line, 1 for a variation on it, 2 for a variation on that, and so on.
  final int depth;

  bool contains(GameNode node) =>
      parts.any((part) => part is BookMove && identical(part.node, node));
}

sealed class BookPart {
  const BookPart();
}

final class BookMove extends BookPart {
  const BookMove(this.node, {required this.hasNumber});

  final MoveNode node;

  /// Black's moves only have one if something comes between them and the move of White.
  final bool hasNumber;
}

/// What the author wrote.
final class BookWords extends BookPart {
  const BookWords(this.text);

  final String text;
}

/// A game as text to read: the moves in lines, what is written about them in between, and every variation
/// in a paragraph of its own, right after the move that it could have replaced.
List<BookParagraph> bookParagraphs(GameNode start) {
  final writer = _Writer();
  final introduction = start.words;
  if (introduction.isNotEmpty) writer.write(BookWords(introduction), depth: 0);
  writer
    ..end()
    ..writeLine(start, depth: 0)
    ..end();
  return writer.paragraphs;
}

/// Only the moves that lead to where [game] is open, and what is written about them, for somebody who has
/// to find the next one. Variations appear when the move that they could have replaced has been made.
List<BookParagraph> bookParagraphsSoFar(Game game) {
  final writer = _Writer();
  final introduction = game.start.words;
  if (introduction.isNotEmpty) writer.write(BookWords(introduction), depth: 0);
  writer.end();
  GameNode parent = game.start;
  for (final move in game.moves) {
    writer
      ..writeMove(move, depth: 0)
      ..writeVariations(parent, except: move, depth: 0);
    parent = move;
  }
  writer.end();
  return writer.paragraphs;
}

/// All moves in the order in which they are read.
List<MoveNode> movesInReadingOrder(GameNode start) => [
  for (final paragraph in bookParagraphs(start))
    for (final part in paragraph.parts)
      if (part is BookMove) part.node,
];

class _Writer {
  final paragraphs = <BookParagraph>[];
  var _parts = <BookPart>[];
  var _depth = 0;
  var _needsNumber = true;

  /// Longer paragraphs are hard to read, and the list can only skip what is not visible paragraph by
  /// paragraph.
  static const _maxMoves = 24;

  /// Words up to here stay in the line of a variation.
  static const _shortWords = 160;

  void write(BookPart part, {required int depth}) {
    if (depth != _depth) end();
    _depth = depth;
    _parts.add(part);
  }

  void end() {
    if (_parts.isNotEmpty) paragraphs.add(BookParagraph(_parts, depth: _depth));
    _parts = [];
    _needsNumber = true;
  }

  void _writeWords(String words, {required int depth}) {
    if (words.isEmpty) return;
    final standsAlone = depth == 0 || words.length > _shortWords;
    if (standsAlone) end();
    write(BookWords(words), depth: depth);
    if (standsAlone) end();
    _needsNumber = true;
  }

  void writeMove(MoveNode move, {required int depth}) {
    _writeWords(move.startingWords, depth: depth);
    if (depth != _depth || _parts.length >= _maxMoves) end();
    write(BookMove(move, hasNumber: _needsNumber || move.side == Side.white), depth: depth);
    _needsNumber = false;
    _writeWords(move.words, depth: depth);
  }

  /// The moves that could have been made after [parent] instead of [except].
  void writeVariations(GameNode parent, {required MoveNode except, required int depth}) {
    if (parent.children.length < 2) return;
    for (final variation in parent.children) {
      if (identical(variation, except)) continue;
      end();
      writeMove(variation, depth: depth + 1);
      writeLine(variation, depth: depth + 1);
    }
    end();
  }

  /// The moves after [node]. A line can be hundreds of moves long, so only variations are recursive.
  void writeLine(GameNode node, {required int depth}) {
    while (node.children.isNotEmpty) {
      final move = node.children.first;
      writeMove(move, depth: depth);
      writeVariations(node, except: move, depth: depth);
      node = move;
    }
  }
}

extension BookWordsOfNode on GameNode {
  /// What is written here, without what only means something to the program that wrote it.
  String get words => _clean(note);
}

extension on MoveNode {
  String get startingWords => _clean(
    [
      for (final comment in startingComments)
        GameNode(position: position, comments: [comment]).note,
    ].join(' '),
  );
}

/// Marks for diagrams, and the brackets of some web sites, which cannot be written in a comment.
String _clean(String text) => text
    .replaceAll('@@StartBracket@@', '(')
    .replaceAll('@@EndBracket@@', ')')
    .replaceAll(RegExp(r'@@StartFEN@@.*?@@EndFEN@@'), ' ')
    .replaceAll(RegExp(r'@@\w+@@|\[[#%][^\]]*\]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
