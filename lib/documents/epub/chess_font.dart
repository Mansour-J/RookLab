import 'package:rooklab/documents/text_document.dart';

// Fonts for chess have pieces in place of letters. A diagram is then a text of eight lines, often with a frame around it.
// Most of these fonts, such as Merida, Cases and Leipzig, have the same letters for the same pieces. Each piece has one
// for light and one for dark squares, so ordinary words are never taken for a board.

const _onLight = {
  ' ': '', '*': '', //
  'p': 'P', 'n': 'N', 'b': 'B', 'r': 'R', 'q': 'Q', 'k': 'K', //
  'o': 'p', 'm': 'n', 'v': 'b', 't': 'r', 'w': 'q', 'l': 'k',
};

final _onDark = {
  '+': '',
  for (final MapEntry(:key, :value) in _onLight.entries)
    if (value.isNotEmpty) key.toUpperCase(): value,
};

/// The upper and the lower edge, with or without letters for the files.
final _upperEdge = RegExp(r'^[1!].{8}[3#]$');
final _lowerEdge = RegExp(r'^[7/].{8}[9)]$');

/// The pieces of a FEN, if these [lines] are a diagram in a font for chess and nothing else.
String? readChessFont(List<String> lines) {
  final hasUpperEdge = lines.isNotEmpty && _upperEdge.hasMatch(lines.first);
  final hasLowerEdge = lines.isNotEmpty && _lowerEdge.hasMatch(lines.last);
  final rows = lines.sublist(hasUpperEdge ? 1 : 0, hasLowerEdge ? lines.length - 1 : lines.length);
  if (rows.length != 8) return null;
  final ranks = <String>[];
  var pieces = 0;
  for (final (row, line) in rows.indexed) {
    final squares = _withoutFrame(line, startsLight: row.isEven);
    if (squares == null) return null;
    final rank = StringBuffer();
    var empty = 0;
    for (var column = 0; column < 8; column++) {
      final piece = ((row + column).isEven ? _onLight : _onDark)[squares[column]];
      if (piece == null) return null;
      if (piece.isEmpty) {
        empty++;
        continue;
      }
      pieces++;
      if (empty > 0) rank.write(empty);
      empty = 0;
      rank.write(piece);
    }
    if (empty > 0) rank.write(empty);
    ranks.add('$rank');
  }
  return pieces < 2 ? null : ranks.join('/');
}

/// The eight squares of a line, which can have a frame on both sides.
String? _withoutFrame(String line, {required bool startsLight}) => switch (line.length) {
  8 => line,
  10 => line.substring(1, 9),
  // A web page has no spaces at the start or the end of a line, and a space is an empty light square.
  7 => startsLight ? ' $line' : '$line ',
  _ => null,
};

/// Puts a board in place of each diagram in a font for chess. Each of its lines can be a paragraph of its own.
///
/// Calls [onMoved] with the old and the new index of every block.
List<Block> withBoards(List<Block> blocks, {required void Function(int from, int to) onMoved}) {
  final result = <Block>[];
  for (var i = 0; i < blocks.length; i++) {
    final board = _boardAt(blocks, i);
    for (var j = i; j < i + (board?.blocks ?? 1); j++) {
      onMoved(j, result.length);
    }
    result.add(board == null ? blocks[i] : BoardBlock(board.fen));
    if (board != null) i += board.blocks - 1;
  }
  return result;
}

({String fen, int blocks})? _boardAt(List<Block> blocks, int start) {
  ({String fen, int blocks})? board;
  final lines = <String>[];
  for (var i = start; i < blocks.length; i++) {
    final block = blocks[i];
    if (block is! Paragraph) break;
    for (final line in block.text.split('\n')) {
      if (line.length < 7 || line.length > 10) return board;
      lines.add(line.replaceAll('\u00A0', ' '));
    }
    if (lines.length > 10) break;
    if (readChessFont(lines) case final fen?) board = (fen: fen, blocks: i - start + 1);
  }
  return board;
}
