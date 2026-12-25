import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';

/// What the board screen shows.
final class BoardState {
  const BoardState({required this.game, this.orientation = Side.white});

  final Game game;

  /// The side at the bottom of the board.
  final Side orientation;
}

/// Lives as long as the app, so that a game survives a visit to another screen.
final boardControllerProvider = NotifierProvider<BoardController, BoardState>(BoardController.new);

class BoardController extends Notifier<BoardState> {
  @override
  BoardState build() => BoardState(game: Game());

  void play(Move move) => _show(state.game.play(move));

  void flip() => state = BoardState(game: state.game, orientation: state.orientation.opposite);

  void newGame() => _show(Game());

  /// Goes back to [game], to undo [newGame].
  void restore(Game game) => _show(game);

  void _show(Game game) => state = BoardState(game: game, orientation: state.orientation);
}
