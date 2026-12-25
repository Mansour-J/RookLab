import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/features/board/saved_board.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// What the Board screen shows.
final class BoardState {
  const BoardState({
    required this.game,
    this.orientation = Side.white,
    this.hasMoveField = false,
    this.pen,
    this.earlier = const [],
    this.later = const [],
  });

  final Game game;

  /// The side at the bottom of the board.
  final Side orientation;

  /// Whether moves can be typed on a device that has no keyboard of its own.
  final bool hasMoveField;

  /// The colour in which touching the board draws, or null while it moves the pieces.
  final CommentShapeColor? pen;

  /// The games to go back to with [BoardController.undo], the most recent one last.
  final List<Game> earlier;

  /// The games to return to with [BoardController.redo], the first one last.
  final List<Game> later;

  /// Whether there is nothing on the board that a new game would remove.
  bool get isNewGame =>
      game.isAtEnd &&
      game.isAtStart &&
      game.position == Chess.initial &&
      game.tags.isEmpty &&
      game.start.comments.isEmpty;

  BoardState copyWith({
    Game? game,
    Side? orientation,
    bool? hasMoveField,
    CommentShapeColor? Function()? pen,
    List<Game>? earlier,
    List<Game>? later,
  }) => BoardState(
    game: game ?? this.game,
    orientation: orientation ?? this.orientation,
    hasMoveField: hasMoveField ?? this.hasMoveField,
    pen: pen == null ? this.pen : pen(),
    earlier: earlier ?? this.earlier,
    later: later ?? this.later,
  );
}

/// Lives as long as the app, so that a game survives a visit to another screen.
final boardControllerProvider = NotifierProvider<BoardController, BoardState>(BoardController.new);

class BoardController extends Notifier<BoardState> {
  /// How many changes can be undone. Every game keeps the nodes that differ from the next one.
  static const _maxUndo = 200;

  @override
  BoardState build() {
    final saved = ref.watch(savedBoardProvider);
    listenSelf((previous, next) {
      if (previous == null) return;
      final BoardState(:game, :orientation) = next;
      if (game != previous.game || orientation != previous.orientation) {
        saved.save(() => writeBoard((game: game, orientation: orientation)));
      }
    });

    try {
      if (saved.initial case final text?) {
        final (:game, :orientation) = readBoard(text);
        return BoardState(game: game, orientation: orientation);
      }
    } on Exception catch (error, stackTrace) {
      // Better a new game than an app that does not start.
      reportStorageError(error, stackTrace, 'while reading the saved board');
    }
    return BoardState(game: Game());
  }

  void play(Move move) => _open(state.game.play(move));

  /// Plays several moves, which is undone in one step.
  void playAll(Iterable<Move> moves) =>
      _open(moves.fold(state.game, (game, move) => game.play(move)));

  void goTo(GameNode node) => _open(state.game.goTo(node));

  void back() => _open(state.game.back());

  void forward() => _open(state.game.forward());

  void nextVariation() => _open(state.game.nextVariation());

  void previousVariation() => _open(state.game.previousVariation());

  void toStart() => _open(state.game.toStart());

  void toEnd() => _open(state.game.toEnd());

  /// Removes the current move and all that follow it.
  void delete() => _open(state.game.delete());

  /// Changes what is written about the current position, and what is thought of the move to it.
  void annotate({required String note, required List<int> glyphs}) {
    final node = state.game.current;
    _open(
      state.game.annotate(
        comments: note == node.note ? null : node.commentsWith(note: note),
        glyphs: glyphs,
      ),
    );
  }

  /// Draws an arrow, or a circle if both squares are the same. Doing it again takes it away.
  void draw(Square from, Square to) {
    final color = state.pen ?? CommentShapeColor.green;
    final node = state.game.current;
    final shape = PgnCommentShape(color: color, from: from, to: to);
    _open(
      state.game.annotate(
        comments: node.commentsWith(drawings: toggleDrawing(node.drawings, shape)),
      ),
    );
  }

  void clearDrawings() {
    final node = state.game.current;
    if (node.drawings.isEmpty) return;
    _open(state.game.annotate(comments: node.commentsWith(drawings: const [])));
  }

  /// Lets every touch of the board draw in this colour, or move the pieces again if it is null.
  void take(CommentShapeColor? pen) => state = state.copyWith(pen: () => pen);

  void makeMainLine() => _open(state.game.makeMainLine());

  void newGame() {
    if (!state.isNewGame) _open(Game());
  }

  void load(Game game, {Side? orientation}) {
    _open(game);
    if (orientation != null) state = state.copyWith(orientation: orientation);
  }

  void undo() {
    if (state.earlier.isEmpty) return;
    state = state.copyWith(
      game: state.earlier.last,
      earlier: state.earlier.sublist(0, state.earlier.length - 1),
      later: [...state.later, state.game],
    );
  }

  void redo() {
    if (state.later.isEmpty) return;
    state = state.copyWith(
      game: state.later.last,
      earlier: [...state.earlier, state.game],
      later: state.later.sublist(0, state.later.length - 1),
    );
  }

  void flip() => state = state.copyWith(orientation: state.orientation.opposite);

  void showMoveField() => state = state.copyWith(hasMoveField: true);

  void hideMoveField() => state = state.copyWith(hasMoveField: false);

  /// Shows [game]. That can be undone if it is a different game, and not the same one at another move.
  void _open(Game game) {
    if (identical(game, state.game)) return;
    if (identical(game.start, state.game.start)) {
      state = state.copyWith(game: game);
      return;
    }
    final tooMany = math.max(0, state.earlier.length - _maxUndo + 1);
    state = state.copyWith(
      game: game,
      earlier: [...state.earlier.skip(tooMany), state.game],
      later: const [],
    );
  }
}
