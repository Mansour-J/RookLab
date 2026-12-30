import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';

/// A game, and what is known about it.
final class ReportState {
  const ReportState({
    required this.game,
    required this.report,
    required this.side,
    required this.orientation,
    this.isPractising = false,
  });

  /// With the signs and the lines of the engine, if the game has been analysed.
  final Game game;

  /// Null until the game has been analysed.
  final GameReport? report;

  /// The side that the user played.
  final Side? side;

  final Side orientation;

  /// Whether the user is looking for better moves.
  final bool isPractising;

  /// The mistakes that are worth a second look: those of the user, if it is known who that is.
  List<ReviewedMove> get keyMoments => report?.keyMoments(side) ?? const [];

  /// How many moves of the main line lead to the current position, or to where it leaves the main line.
  int get index {
    var node = game.start;
    var index = 0;
    for (final move in game.moves) {
      if (!identical(node.children.first, move)) break;
      node = move;
      index++;
    }
    return index;
  }

  /// Which of the [keyMoments] the current move is, beginning with 1, or null if it is none of them.
  int? get momentNumber {
    if (index == 0 || !game.isMainLine) return null;
    final found = keyMoments.indexOf(report!.moves[index - 1]);
    return found < 0 ? null : found + 1;
  }

  /// The arrows that show what matters here: before a mistake what was better and what was played, and
  /// after it the answer that makes it one.
  ({Move? best, Move? bad}) get arrows {
    const none = (best: null, bad: null);
    final report = this.report;
    if (report == null || !game.isMainLine) return none;
    final next = report.moves.elementAtOrNull(index);
    if (next?.judgement != null) {
      return (best: _onBoard(next!.positionBefore, next.before), bad: next.node.onBoard);
    }
    final last = index == 0 ? null : report.moves[index - 1];
    if (last?.judgement == null) return none;
    return (best: null, bad: _onBoard(last!.node.position, last.after));
  }

  static Move? _onBoard(Position position, AnalysedPosition analysis) =>
      switch (analysis.line.firstOrNull) {
        final move? => Game(position).play(move).moves.single.onBoard,
        null => null,
      };

  ReportState copyWith({Game? game, Side? orientation, bool? isPractising}) => ReportState(
    game: game ?? this.game,
    report: report,
    side: side,
    orientation: orientation ?? this.orientation,
    isPractising: isPractising ?? this.isPractising,
  );

  ReportState withSide(Side? side) =>
      ReportState(game: game, report: report, side: side, orientation: side ?? orientation);
}

/// The report on the game with an identifier, or null if there is no such game.
final reportProvider = NotifierProvider.autoDispose.family<ReportController, ReportState?, String>(
  ReportController.new,
);

class ReportController extends Notifier<ReportState?> {
  ReportController(this._id);

  final String _id;

  @override
  ReportState? build() {
    listenSelf((before, now) {
      if (before?.report == null && now?.report != null) {
        ref.read(countProvider)(Event.reportOpen(isOwn: now!.side != null));
      }
    });
    // Not everything about the game: which side the user played changes here first.
    ref.watch(
      gameLibraryProvider.select((games) {
        final row = games.where((row) => row.id == _id).firstOrNull;
        return row == null ? null : (row.isAnalysed, row.whiteAccuracy, row.blackAccuracy);
      }),
    );
    // A new report can say the same about both sides as the one before.
    ref.watch(gameAnalyserProvider.select((analyser) => analyser.progressOf(_id) == null));
    final stored = ref.read(gameLibraryProvider.notifier).read(_id);
    if (stored == null) return null;
    // What the user is working on stays until they are done with it.
    if (stateOrNull case final state? when state.isPractising) return state;

    final analysis = stored.analysis;
    final report = analysis == null ? null : GameReport(stored.game, analysis);
    final side = stored.row.userSide;
    final previous = stateOrNull;
    final game = report?.annotate(stored.game) ?? stored.game;
    return ReportState(
      game: game.goAlong(previous?.game.path ?? const []),
      report: report,
      side: side,
      orientation: previous?.orientation ?? side ?? Side.white,
    );
  }

  void _open(Game game) => state = state?.copyWith(game: game);

  void goTo(GameNode node) => _open(state!.game.goTo(node));
  void back() => _open(state!.game.back());
  void forward() => _open(state!.game.forward());
  void toStart() => _open(state!.game.toStart());
  void toEnd() => _open(state!.game.toEnd());

  MoveSteps stepsIn(Game game) => (
    toStart: game.isAtStart ? null : toStart,
    back: game.isAtStart ? null : back,
    forward: game.isAtEnd ? null : forward,
    toEnd: game.isAtEnd ? null : toEnd,
  );

  /// Goes to the position after this many moves of the main line.
  void goToMove(int index) => _open(state!.game.goAlong(List.filled(index, 0)));

  /// Goes to the position after a move from the report.
  void goToReviewed(ReviewedMove move) => goToMove(state!.report!.moves.indexOf(move) + 1);

  /// Goes to the next key moment, or to the previous one if [offset] is -1. Returns the number of moves
  /// that lead there, or null if there is none.
  int? keyMomentFrom(ReportState state, int offset) {
    final report = state.report;
    if (report == null) return null;
    final indexes = state.keyMoments.map((move) => report.moves.indexOf(move) + 1);
    return offset < 0
        ? indexes.where((index) => index < state.index).lastOrNull
        : indexes.where((index) => index > state.index).firstOrNull;
  }

  /// Goes there, or is null if there is none.
  VoidCallback? toMomentFrom(ReportState state, int offset) =>
      keyMomentFrom(state, offset) == null ? null : () => toKeyMoment(offset);

  void toKeyMoment(int offset) {
    if (keyMomentFrom(state!, offset) case final index?) goToMove(index);
  }

  /// Shows what the engine would have played instead of a move from the report.
  void showBest(ReviewedMove move) {
    final index = state!.report!.moves.indexOf(move);
    final before = state!.game.goAlong(List.filled(index, 0));
    final best = move.before.line.firstOrNull;
    final child = before.current.children.where((child) => child.move == best).firstOrNull;
    if (child != null) _open(before.goTo(child));
  }

  void flip() => state = state!.copyWith(orientation: state!.orientation.opposite);

  void setSide(Side? side) {
    ref.read(gameLibraryProvider.notifier).setSide(_id, side);
    state = state!.withSide(side);
  }

  /// Lets the user look for better moves than those they made, if there were mistakes.
  void startPractice() {
    if (state!.keyMoments.isEmpty) return;
    state = state!.copyWith(isPractising: true);
    ref.read(countProvider)(Event.practiceStart());
  }

  void stopPractice() {
    state = state!.copyWith(isPractising: false);
    // There may be a new report by now.
    ref.invalidateSelf();
  }
}
