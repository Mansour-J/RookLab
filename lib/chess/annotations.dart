import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';

export 'package:dartchess/dartchess.dart' show CommentShapeColor, PgnCommentShape;

/// What people write and draw at a point in a game. PGN keeps it in comments, together with what
/// programs have noted there, such as the time on the clock.
extension Annotations on GameNode {
  /// All comments here as one.
  PgnComment get _comment {
    final all = comments.map(PgnComment.fromPgn).toList();
    final texts = [
      for (final comment in all)
        if (comment.text?.trim() case final text? when text.isNotEmpty) text,
    ];
    return PgnComment(
      text: texts.isEmpty ? null : texts.join(' '),
      shapes: [for (final comment in all) ...comment.shapes],
      clock: all.map((it) => it.clock).nonNulls.firstOrNull,
      emt: all.map((it) => it.emt).nonNulls.firstOrNull,
      eval: all.map((it) => it.eval).nonNulls.firstOrNull,
      commands: [for (final comment in all) ...comment.commands],
    );
  }

  /// What was written here. Line breaks in a PGN file only keep its lines short.
  String get note => _comment.text?.replaceAll(RegExp(r'\s+'), ' ') ?? '';

  /// Arrows, and circles, which begin and end on the same square.
  List<PgnCommentShape> get drawings => _comment.shapes;

  /// The comments as they are with another [note] or other [drawings].
  List<String> commentsWith({
    String? note,
    List<PgnCommentShape>? drawings,
    PgnEvaluation? evaluation,
  }) {
    final old = _comment;
    // Braces and brackets have a meaning in PGN. A note cannot hold them.
    final text = (note ?? this.note).replaceAll(RegExp(r'[{}\[\]]'), '').trim();
    final comment = PgnComment(
      text: text.isEmpty ? null : text,
      shapes: drawings ?? old.shapes,
      clock: old.clock,
      emt: old.emt,
      eval: evaluation ?? old.eval,
      commands: old.commands,
    ).makeComment();
    return comment.isEmpty ? const [] : [comment];
  }
}

/// What the author of a book or a study wrote, to read on a page.
extension AuthorWords on GameNode {
  /// What is written here, without what only means something to the program that wrote it.
  String get words => _clean(note);
}

extension AuthorWordsBefore on MoveNode {
  /// What is written before the move.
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

/// Draws [shape], or takes it away if it is there. One of another colour takes its place.
List<PgnCommentShape> toggleDrawing(List<PgnCommentShape> drawings, PgnCommentShape shape) => [
  for (final other in drawings)
    if (other.from != shape.from || other.to != shape.to) other,
  if (!drawings.contains(shape)) shape,
];
