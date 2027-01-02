import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/features/board/saved_board.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/studies/studies.dart';

/// A game that was on the board, and the study that it belonged to.
typedef EarlierBoard = ({Game game, String? study});

/// What the Board screen shows.
final class BoardState {
  const BoardState({
    required this.game,
    this.orientation = Side.white,
    this.hasMoveField = false,
    this.pen,
    this.study,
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

  /// The identifier of the study that the game belongs to, if it does. Everything that is changed is kept there.
  final String? study;

  /// What to go back to with [BoardController.undo], the most recent one last.
  final List<EarlierBoard> earlier;

  /// What to return to with [BoardController.redo], the first one last.
  final List<EarlierBoard> later;

  /// Whether there is nothing on the board that a new game would remove.
  bool get isNewGame =>
      study == null &&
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
    String? Function()? study,
    List<EarlierBoard>? earlier,
    List<EarlierBoard>? later,
  }) => BoardState(
    game: game ?? this.game,
    orientation: orientation ?? this.orientation,
    hasMoveField: hasMoveField ?? this.hasMoveField,
    pen: pen == null ? this.pen : pen(),
    study: study == null ? this.study : study(),
    earlier: earlier ?? this.earlier,
    later: later ?? this.later,
  );
}

/// The study that the game on the board belongs to. Null if there is none, or not any more.
final boardStudyProvider = Provider<Study?>((ref) {
  final id = ref.watch(boardControllerProvider.select((state) => state.study));
  return id == null ? null : ref.watch(studyProvider(id));
});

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
      final BoardState(:game, :orientation, :study) = next;
      final isOther = study != previous.study;
      if (isOther || game != previous.game || orientation != previous.orientation) {
        saved.save(() => writeBoard((game: game, orientation: orientation, study: study)));
      }
      // Nothing has changed if only another move of it is open.
      if (study != null && !isOther && !identical(game.start, previous.game.start)) {
        ref
            .read(studiesProvider.notifier)
            .change(study, (study) => study.copyWith(game: game.toStart()));
      }
    });

    try {
      if (saved.initial case final text?) {
        final (:game, :orientation, :study) = readBoard(text);
        return BoardState(game: game, orientation: orientation, study: study);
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
    if (!state.isNewGame) load(Game());
  }

  /// Puts another game on the board. If it belongs to a [study], everything that is changed is kept there.
  void load(Game game, {Side? orientation, String? study}) {
    final tooMany = math.max(0, state.earlier.length - _maxUndo + 1);
    state = state.copyWith(
      game: game,
      orientation: orientation,
      study: () => study,
      earlier: [...state.earlier.skip(tooMany), (game: state.game, study: state.study)],
      later: const [],
    );
  }

  /// From now on, the game on the board belongs to this [study].
  void keepIn(String study) => state = state.copyWith(study: () => study);

  /// Shows the same game with something added to it.
  void extend(Game game) => _open(game);

  void undo() {
    if (state.earlier.isEmpty) return;
    final (:game, :study) = state.earlier.last;
    state = state.copyWith(
      game: game,
      study: () => study,
      earlier: state.earlier.sublist(0, state.earlier.length - 1),
      later: [...state.later, (game: state.game, study: state.study)],
    );
  }

  void redo() {
    if (state.later.isEmpty) return;
    final (:game, :study) = state.later.last;
    state = state.copyWith(
      game: game,
      study: () => study,
      earlier: [...state.earlier, (game: state.game, study: state.study)],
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
      earlier: [...state.earlier.skip(tooMany), (game: state.game, study: state.study)],
      later: const [],
    );
  }
}
