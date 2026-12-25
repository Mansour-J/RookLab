import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game_line.dart';

/// What the board screen shows.
final class BoardState {
  const BoardState({required this.line, this.orientation = Side.white});

  final GameLine line;

  /// The side at the bottom of the board.
  final Side orientation;
}

/// Lives as long as the app, so that a game survives a visit to another screen.
final boardControllerProvider = NotifierProvider<BoardController, BoardState>(BoardController.new);

class BoardController extends Notifier<BoardState> {
  @override
  BoardState build() => BoardState(line: GameLine());

  void play(Move move) => _show(state.line.play(move));

  void flip() => state = BoardState(line: state.line, orientation: state.orientation.opposite);

  void newGame() => _show(GameLine());

  /// Goes back to [line], to undo [newGame].
  void restore(GameLine line) => _show(line);

  void _show(GameLine line) => state = BoardState(line: line, orientation: state.orientation);
}
