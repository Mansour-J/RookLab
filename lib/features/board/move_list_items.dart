import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';

/// Something that takes the full width of the move list.
sealed class MoveListItem {
  const MoveListItem();
}

/// A move of the main line and the answer to it. One is missing if the game starts or stops halfway,
/// or if something about White's move comes in between.
final class MoveRow extends MoveListItem {
  const MoveRow({required this.number, this.white, this.black});

  final int number;
  final MoveNode? white;
  final MoveNode? black;
}

/// A comment on the main line.
final class CommentItem extends MoveListItem {
  const CommentItem(this.text);

  final String text;
}

/// A variation on the main line, with its own variations in brackets.
final class VariationItem extends MoveListItem {
  const VariationItem(this.parts);

  final List<VariationPart> parts;
}

/// A piece of the running text of a variation.
sealed class VariationPart {
  const VariationPart({this.opening = '', this.closing = ''});

  /// The brackets before and after this part. They belong to it, so that no line ends or starts with a
  /// bracket on its own.
  final String opening;
  final String closing;

  VariationPart _inBrackets({bool opens = false, bool closes = false});
}

final class VariationMove extends VariationPart {
  const VariationMove(this.node, {required this.hasNumber, super.opening, super.closing});

  final MoveNode node;

  /// Whether to show the number of the move. Black's moves only have one if something comes between
  /// them and the move of White.
  final bool hasNumber;

  @override
  VariationMove _inBrackets({bool opens = false, bool closes = false}) => VariationMove(
    node,
    hasNumber: hasNumber,
    opening: opens ? '($opening' : opening,
    closing: closes ? '$closing)' : closing,
  );
}

final class VariationComment extends VariationPart {
  const VariationComment(this.text, {super.opening, super.closing});

  final String text;

  @override
  VariationComment _inBrackets({bool opens = false, bool closes = false}) => VariationComment(
    text,
    opening: opens ? '($opening' : opening,
    closing: closes ? '$closing)' : closing,
  );
}

/// The move list of the game that begins with [start].
List<MoveListItem> moveListItems(GameNode start) {
  final items = <MoveListItem>[];
  MoveNode? white;

  void endRow({MoveNode? black}) {
    final first = white ?? black;
    if (first != null) items.add(MoveRow(number: first.number, white: white, black: black));
    white = null;
  }

  void addComments(List<String> comments) {
    final texts = _readable(comments);
    if (texts.isEmpty) return;
    endRow();
    items.addAll(texts.map(CommentItem.new));
  }

  addComments(start.comments);
  GameNode node = start;
  while (node.children.isNotEmpty) {
    final [next, ...variations] = node.children;
    addComments(next.startingComments);
    if (next.side == Side.white) {
      white = next;
    } else {
      endRow(black: next);
    }
    addComments(next.comments);
    if (variations.isNotEmpty) endRow();
    for (final variation in variations) {
      items.add(VariationItem(_line(variation)));
    }
    node = next;
  }
  endRow();
  return items;
}

/// The line that begins with [first], up to its end.
List<VariationPart> _line(MoveNode first) {
  final parts = <VariationPart>[];
  var needsNumber = true;

  void addComments(List<String> comments) {
    final texts = _readable(comments);
    parts.addAll(texts.map(VariationComment.new));
    if (texts.isNotEmpty) needsNumber = true;
  }

  void addMove(MoveNode move) {
    addComments(move.startingComments);
    parts.add(VariationMove(move, hasNumber: needsNumber || move.side == Side.white));
    needsNumber = false;
    addComments(move.comments);
  }

  addMove(first);
  var node = first;
  while (node.children.isNotEmpty) {
    final [next, ...variations] = node.children;
    addMove(next);
    for (final variation in variations) {
      final nested = _line(variation);
      nested.first = nested.first._inBrackets(opens: true);
      nested.last = nested.last._inBrackets(closes: true);
      parts.addAll(nested);
      needsNumber = true;
    }
    node = next;
  }
  return parts;
}

/// What people wrote in [comments], without the commands for programs. Line breaks in a PGN file only
/// keep its lines short, so they are left out as well.
List<String> _readable(List<String> comments) => [
  for (final comment in comments)
    if (PgnComment.fromPgn(comment).text?.trim() case final text? when text.isNotEmpty)
      text.replaceAll(RegExp(r'\s+'), ' '),
];
