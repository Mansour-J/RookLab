import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/storage/study_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/traps.dart';

/// The time. Tests have their own.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// After how many days something comes back that went well for the first, second, third and fourth time.
/// After the fifth time, the user knows it.
const _daysUntilNext = [1, 3, 7, 21];

/// Everything that the user trains, and how it went.
final class TrainingState {
  TrainingState({
    required this._reviews,
    required this.attempts,
    this.themes = const {},
    this.inSets = const [],
    this.inStudies = const [],
    required DateTime now,
  }) : today = dayOf(now);

  final Map<TrainingKind, List<ReviewRow>> _reviews;

  /// What the puzzles that the user has done were about, where that is known, by their names.
  final Map<String, String> themes;

  /// The oldest first.
  final List<AttemptRow> attempts;

  /// When puzzles of sets were done, how many, and how many of them were solved: in Woodpecker and by spaced
  /// repetition. They are no [attempts], because most of them come again and again, and say nothing about how good the
  /// user is.
  final List<({DateTime at, int count, int solved})> inSets;

  /// When cards of studies were trained. They are neither [attempts] nor puzzles.
  final List<DateTime> inStudies;

  /// The start of the current day.
  final DateTime today;

  List<ReviewRow> reviews(TrainingKind kind) => _reviews[kind] ?? const [];

  /// What should be done today, that which has been waiting the longest first. With [inDays], what will be due then if
  /// nothing is done before.
  List<ReviewRow> due(TrainingKind kind, {int inDays = 0}) => [
    for (final review in reviews(kind))
      if (review.dueAt case final dueAt? when dueAt.isBefore(dayAfter(today, inDays + 1))) review,
  ];

  int known(TrainingKind kind) => reviews(kind).where((review) => review.dueAt == null).length;

  /// What to train in [repertoire]: first what is due, that which has been waiting the longest first, and then what
  /// is new, from the first moves on.
  ({List<RepertoirePosition> due, List<RepertoirePosition> unseen, int known}) positionsIn(
    Repertoire repertoire,
  ) {
    final positions = {for (final position in repertoire.positions) position.item: position};
    // What is not in the repertoire any more stays stored, in case it comes back.
    return (
      due: [for (final review in due(TrainingKind.repertoire)) ?positions[review.item]],
      unseen: [
        for (final MapEntry(key: item, value: position) in positions.entries)
          if (!_positionsSeen.contains(item)) position,
      ],
      known: reviews(TrainingKind.repertoire)
          .where((it) => it.dueAt == null && positions.containsKey(it.item))
          .length,
    );
  }

  late final Set<String> _positionsSeen = {
    for (final review in reviews(TrainingKind.repertoire)) review.item,
  };

  late final List<AttemptRow> puzzles = [
    for (final attempt in attempts)
      if (attempt.kind == TrainingKind.puzzle) attempt,
  ];

  late final int puzzleRating = puzzles.lastOrNull?.rating ?? initialPuzzleRating;

  /// How many puzzles of any kind the user has done, and how many of them they have solved. Those of sets count each
  /// time.
  late final ({int solved, int count}) allPuzzles = () {
    final attempted = attempts.where(
      (it) => it.kind == TrainingKind.puzzle || it.kind == TrainingKind.ownPuzzle,
    );
    var (solved, count) = (attempted.where((it) => it.isSolved).length, attempted.length);
    for (final it in inSets) {
      solved += it.solved;
      count += it.count;
    }
    return (solved: solved, count: count);
  }();

  /// How many more puzzles it takes until the [puzzleRating] says something.
  late final int puzzlesUntilRating = math.max(0, settlingPuzzles - puzzles.length);

  /// Whether the user has trained anything yet.
  bool get isEmpty => attempts.isEmpty && inSets.isEmpty && inStudies.isEmpty;

  late final int doneToday =
      attempts.where((it) => !it.doneAt.isBefore(today)).length +
      inStudies.where((it) => !it.isBefore(today)).length +
      inSets.fold(0, (sum, it) => it.at.isBefore(today) ? sum : sum + it.count);

  /// Whether the user solved each of the puzzles from their games the last time they tried it.
  late final Map<String, bool> ownPuzzles = {
    for (final attempt in attempts)
      if (attempt.kind == TrainingKind.ownPuzzle) attempt.item: attempt.isSolved,
  };

  /// How many days in a row the user has trained, up to today or yesterday.
  late final int daysInARow = () {
    final days = {
      for (final attempt in attempts) dayOf(attempt.doneAt),
      for (final (:at, count: _, solved: _) in inSets) dayOf(at),
      for (final at in inStudies) dayOf(at),
    };
    var day = days.contains(today) ? today : dayAfter(today, -1);
    var count = 0;
    while (days.contains(day)) {
      count++;
      day = dayAfter(day, -1);
    }
    return count;
  }();
}

/// The start of the day of [time].
DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// Not a number of hours, because some days have 23 or 25.
DateTime dayAfter(DateTime day, int days) => DateTime(day.year, day.month, day.day + days);

/// How many days there are from the day of [one] to that of the [other].
int daysBetween(DateTime one, DateTime other) => DateTime.utc(
  other.year,
  other.month,
  other.day,
).difference(DateTime.utc(one.year, one.month, one.day)).inDays;

/// A mistake from one of the games of the user.
typedef Mistake = ({ReviewRow review, LibraryGame source, ReviewedMove move, GameReport report});

final trainingProvider = NotifierProvider<Training, TrainingState>(Training.new);

class Training extends Notifier<TrainingState> {
  TrainingTable get _table => TrainingTable(ref.read(databaseProvider));

  DateTime get _now => ref.read(clockProvider)();

  @override
  TrainingState build() {
    ref
      ..watch(gameLibraryProvider)
      ..watch(restoredProvider);
    ref.read(databaseProvider).inTransaction(() => _table.readNewGames().forEach(_takeMistakes));
    return _read();
  }

  TrainingState _read() => TrainingState(
    reviews: {for (final kind in TrainingKind.values) kind: _table.readReviews(kind)},
    attempts: _table.readAttempts(),
    themes: _table.readThemes(),
    inSets: [
      ...WoodpeckerTable(ref.read(databaseProvider)).readTimes(),
      ...SpacedTable(ref.read(databaseProvider)).readTimes(),
    ],
    inStudies: StudyTable(ref.read(databaseProvider)).readTimes(),
    now: _now,
  );

  /// Reads everything again. A new day may have begun.
  void refresh() => state = _read();

  /// The mistakes of the user in a game are to be trained. If nobody knows which side that was, it has
  /// none.
  void _takeMistakes(String id) {
    final source = ref.read(gameLibraryProvider.notifier).read(id);
    final analysis = source?.analysis;
    final side = source?.row.userSide;
    final report = analysis == null ? null : GameReport(source!.game, analysis);
    final items = {
      if (report != null && side != null)
        for (final move in report.keyMoments(side))
          // Without a better move there is nothing to find.
          if (move.before.line.isNotEmpty) '${report.moves.indexOf(move)}',
    };
    for (final item in _table.readMistakesOf(id)) {
      if (!items.contains(item)) _table.removeReview(TrainingKind.mistake, item, gameId: id);
    }
    for (final item in items) {
      _table.addReview(TrainingKind.mistake, item, gameId: id, id: newId(), now: _now);
    }
    _table.markGame(id);
  }

  /// Null if its game has no analysis any more.
  Mistake? readMistake(ReviewRow review) {
    final source = ref.read(gameLibraryProvider.notifier).read(review.gameId!);
    final analysis = source?.analysis;
    final index = int.parse(review.item);
    if (analysis == null || index + 1 >= analysis.positions.length) return null;
    final report = GameReport(source!.game, analysis);
    return (review: review, source: source, move: report.moves[index], report: report);
  }

  /// Remembers how it went, and decides when it comes back.
  void finishReview(TrainingKind kind, ReviewRow review, {required bool isSolved}) {
    final level = isSolved ? review.level + 1 : 0;
    final now = _now;
    ref.read(databaseProvider).inTransaction(() {
      _table
        ..updateReview(kind, (
          item: review.item,
          gameId: review.gameId,
          level: level,
          dueAt: level > _daysUntilNext.length
              ? null
              // Something that went wrong comes back tomorrow, like something new.
              : dayAfter(dayOf(now), level == 0 ? 1 : _daysUntilNext[level - 1]),
        ), now: now)
        ..addAttempt((
          kind: kind,
          item: [?review.gameId, review.item].join(' '),
          isSolved: isSolved,
          rating: null,
          doneAt: now,
        ), id: newId());
    });
    refresh();
  }

  /// Does nothing if the user trains it already.
  void addOpening(OpeningLine line) {
    _table.addReview(TrainingKind.opening, '$line', id: newId(), now: _now);
    refresh();
  }

  /// Returns how to bring it back.
  void Function() removeOpening(OpeningLine line) {
    final restore = _table.removeReview(TrainingKind.opening, '$line');
    refresh();
    return () {
      restore();
      refresh();
    };
  }

  /// A position in a repertoire becomes something to repeat when the user has met it once.
  void finishPosition(RepertoirePosition position, {required bool isSolved}) {
    _table.addReview(TrainingKind.repertoire, position.item, id: newId(), now: _now);
    final review = _table
        .readReviews(TrainingKind.repertoire)
        .firstWhere((it) => it.item == position.item);
    finishReview(TrainingKind.repertoire, review, isSolved: isSolved);
  }

  /// A trap becomes something to repeat when the user has seen it once.
  void finishTrap(Trap trap, {required bool isSolved}) {
    _table.addReview(TrainingKind.trap, trap.name, id: newId(), now: _now);
    final review = _table.readReviews(TrainingKind.trap).firstWhere((it) => it.item == trap.name);
    finishReview(TrainingKind.trap, review, isSolved: isSolved);
  }

  /// Returns by how much the rating changed. With a hint it stays as it is, because that says little about what is
  /// too difficult.
  int finishPuzzle(Puzzle puzzle, {required bool isSolved, bool hadHint = false}) {
    final before = state.puzzleRating;
    final after = hadHint
        ? before
        : puzzleRatingAfter(
            rating: before,
            puzzleRating: puzzle.rating,
            isSolved: isSolved,
            puzzlesDone: state.puzzles.length,
          );
    _table.addAttempt(
      (kind: TrainingKind.puzzle, item: puzzle.id, isSolved: isSolved, rating: after, doneAt: _now),
      id: newId(),
      themes: puzzle.themes.map((theme) => theme.name).join(' '),
    );
    refresh();
    return after - before;
  }

  /// A puzzle from the games of the user. It has no rating, so that of the user stays the same.
  void finishOwnPuzzle(String id, {required bool isSolved}) {
    _table.addAttempt((
      kind: TrainingKind.ownPuzzle,
      item: id,
      isSolved: isSolved,
      rating: null,
      doneAt: _now,
    ), id: newId());
    refresh();
  }
}
