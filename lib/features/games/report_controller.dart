import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/library/move_judge.dart';

/// A game, and what is known about it.
final class ReportState {
  const ReportState({
    required this.game,
    required this.report,
    required this.side,
    required this.orientation,
    this.practice,
  });

  /// With the signs and the lines of the engine, if the game has been analysed.
  final Game game;

  /// Null until the game has been analysed.
  final GameReport? report;

  /// The side that the user played.
  final Side? side;

  final Side orientation;

  /// Set while the user looks for better moves.
  final Practice? practice;

  /// The game that is on the board.
  Game get shown => practice?.game ?? game;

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

  ReportState copyWith({Game? game, Side? orientation, Practice? practice}) => ReportState(
    game: game ?? this.game,
    report: report,
    side: side,
    orientation: orientation ?? this.orientation,
    practice: practice ?? this.practice,
  );

  ReportState withSide(Side? side) =>
      ReportState(game: game, report: report, side: side, orientation: side ?? orientation);

  ReportState withoutPractice() =>
      ReportState(game: game, report: report, side: side, orientation: orientation);
}

/// Looking for better moves than those in the game, one mistake after the other.
final class Practice {
  Practice(this.moments, {this.number = 0, this.solved = const {}})
    : game = _before(moments[number]),
      isChecking = false,
      verdict = null,
      isRevealed = false;

  const Practice._({
    required this.moments,
    required this.number,
    required this.solved,
    required this.game,
    required this.isChecking,
    required this.verdict,
    required this.isRevealed,
  });

  final List<ReviewedMove> moments;

  /// Which of the [moments] this is about.
  final int number;

  /// The numbers of the moments for which the user found a good move by themselves.
  final Set<int> solved;

  /// The position in which the mistake was made, and the move that the user tries.
  final Game game;

  /// Whether the engine is looking at that move.
  final bool isChecking;

  final Verdict? verdict;

  /// Whether the user asked for the answer.
  final bool isRevealed;

  ReviewedMove get moment => moments[number];

  /// Whether the user has seen a good move.
  bool get isDone => isRevealed || verdict == Verdict.best || verdict == Verdict.good;

  bool get isLast => number == moments.length - 1;

  static Game _before(ReviewedMove moment) => Game(moment.positionBefore);

  Practice _with({
    Game? game,
    bool isChecking = false,
    Verdict? verdict,
    bool isRevealed = false,
    Set<int>? solved,
  }) => Practice._(
    moments: moments,
    number: number,
    solved: solved ?? this.solved,
    game: game ?? this.game,
    isChecking: isChecking,
    verdict: verdict,
    isRevealed: isRevealed,
  );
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
    // Not everything about the game: which side the user played changes here first.
    ref.watch(
      gameLibraryProvider.select((games) {
        final row = games.where((row) => row.id == _id).firstOrNull;
        return row == null ? null : (row.isAnalysed, row.whiteAccuracy, row.blackAccuracy);
      }),
    );
    final stored = ref.read(gameLibraryProvider.notifier).read(_id);
    if (stored == null) return null;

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

  void startPractice() {
    final moments = state!.keyMoments;
    if (moments.isNotEmpty) _practise(Practice(moments));
  }

  void _practise(Practice practice) =>
      state = state!.copyWith(practice: practice, orientation: practice.moment.node.side);

  void stopPractice() => state = state!.withoutPractice();

  void nextMistake() {
    final practice = state!.practice!;
    if (practice.isLast) {
      stopPractice();
    } else {
      _practise(Practice(practice.moments, number: practice.number + 1, solved: practice.solved));
    }
  }

  void tryAgain() => _practise(state!.practice!._with(game: state!.practice!.game.toStart()));

  void showAnswer() {
    final practice = state!.practice!;
    final best = practice.moment.before.line.first;
    _practise(
      practice._with(game: Game(practice.moment.positionBefore).play(best), isRevealed: true),
    );
  }

  /// The user tries [move] instead of the one from the game.
  Future<void> attempt(Move move) async {
    final practice = state!.practice!;
    if (practice.isDone || practice.isChecking) return;
    final attempt = practice._with(game: practice.game.toStart().play(move), isChecking: true);
    _practise(attempt);

    // The engine only runs while somebody listens.
    final listening = ref.listen(engineProvider, (_, _) {});
    try {
      Verdict? verdict;
      if (attempt.game.moves.last.move == practice.moment.node.move) {
        verdict = Verdict.wrong;
      } else {
        Engine? engine;
        while (verdict == null) {
          try {
            engine = await ref.read(engineProvider.future);
          } on Exception {
            engine = null;
          }
          try {
            verdict = await judgeMove(
              attempt.game,
              before: practice.moment.before,
              depth: state?.report?.depth ?? 16,
              engine: engine,
            );
          } on EngineException {
            verdict = await judgeMove(
              attempt.game,
              before: practice.moment.before,
              depth: 0,
              engine: null,
            );
          }
          // The user may have gone on in the meantime.
          if (!ref.mounted || !identical(state?.practice, attempt)) return;
        }
      }
      _practise(
        attempt._with(
          verdict: verdict,
          solved: verdict == Verdict.wrong ? null : {...attempt.solved, attempt.number},
        ),
      );
    } finally {
      listening.close();
    }
  }
}
