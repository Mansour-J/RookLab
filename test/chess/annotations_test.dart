import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game_text.dart';

void main() {
  const arrow = PgnCommentShape(color: CommentShapeColor.green, from: Square.e2, to: Square.e4);
  const circle = PgnCommentShape(color: CommentShapeColor.red, from: Square.d5, to: Square.d5);

  test('a note leaves the clock and unknown commands alone', () {
    final game = readGame('1. e4 { [%clk 0:05:00] [%foo 12] Old words } e5 *').game.toEnd().back();
    expect(game.current.note, 'Old words');
    final changed = game.annotate(comments: game.current.commentsWith(note: 'New words'));
    expect(changed.current.note, 'New words');
    expect(changed.current.comments.single, contains('[%clk 0:05:00]'));
    expect(changed.current.comments.single, contains('[%foo 12]'));
    // The moves after it are still there.
    expect(changed.toEnd().moves, hasLength(2));
    final removed = changed.annotate(comments: changed.current.commentsWith(note: ''));
    expect(removed.current.note, isEmpty);
    expect(removed.current.comments.single, contains('[%clk 0:05:00]'));
  });

  test('everything survives being written and read', () {
    final start = readGame('1. e4 e5 *').game;
    final atStart = start.annotate(comments: start.current.commentsWith(note: 'Before the game'));
    final game = atStart.toEnd();
    final annotated = game.annotate(
      comments: game.current.commentsWith(note: 'A {strange} [%note]', drawings: [arrow, circle]),
      glyphs: [3, 10],
    );
    final read = readGame(writePgn(annotated)).game;
    expect(read.start.note, 'Before the game');
    final last = read.toEnd();
    expect(last.current.note, 'A strange %note');
    expect(last.current.drawings, unorderedEquals([arrow, circle]));
    expect(last.moves.last.glyphs, [3, 10]);
  });

  test('without anything there is no comment', () {
    final game = readGame('1. e4 *').game.toEnd();
    expect(game.current.commentsWith(note: '  '), isEmpty);
  });

  test('drawing twice takes it away, another colour replaces it', () {
    expect(toggleDrawing([], arrow), [arrow]);
    expect(toggleDrawing([arrow, circle], arrow), [circle]);
    const red = PgnCommentShape(color: CommentShapeColor.red, from: Square.e2, to: Square.e4);
    expect(toggleDrawing([arrow], red), [red]);
  });
}
