import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/statistics/names.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/updates/update_installer.dart';

/// Everything that is counted. STATISTICS.md says which question each of them answers, and the privacy policy
/// tells everybody about each. A test keeps the three the same.
///
/// A name has a category, an object, and a verb in the present tense. The charts look for these names, so
/// never change one that has been released.
enum EventKind {
  visitStart('app:visit_start', {Property.daysOfUse}),
  visitContinue('app:visit_continue', {Property.minutes}),
  areaUse('app:area_use', {Property.area}),
  downloadFinish('app:download_finish', {Property.download, Property.outcome}),
  actionFail('app:action_fail', {Property.part, Property.problem}),
  itemRemove('app:item_remove', {Property.item}),
  changeUndo('app:change_undo', {Property.item}),
  sourceAdd('games:source_add', {Property.source}),
  playerClaim('games:player_claim', {Property.source}),
  analysisFinish('games:analysis_finish', {Property.games}),
  reportOpen('games:report_open', {Property.isOwn}),
  practiceStart('games:practice_start'),
  gameStart('play:game_start', {
    Property.opponent,
    Property.opponentLevel,
    Property.start,
    Property.hasClock,
  }),
  gameFinish('play:game_finish', {
    Property.opponent,
    Property.opponentLevel,
    Property.result,
    Property.moves,
  }),
  exerciseFinish('training:exercise_finish', {
    Property.kind,
    Property.isSolved,
    Property.level,
    Property.place,
  }),
  runFinish('training:run_finish', {Property.kind, Property.score, Property.end}),
  cycleFinish('training:cycle_finish', {Property.cycle}),
  openingLearn('training:opening_learn', {Property.way}),
  puzzleDecide('training:puzzle_decide', {Property.decision}),
  pictureRead('scan:picture_read', {Property.boards}),
  positionUse('scan:position_use', {Property.corrections}),
  feedbackOpen('settings:feedback_open'),
  feedbackSend('settings:feedback_send');

  const EventKind(this.key, [this.properties = const {}]);

  /// As PostHog knows it.
  final String key;

  /// All that can be said about it. Not everything has to be.
  final Set<Property> properties;

  /// Whether the second time in a visit says nothing new.
  bool get isOncePerVisit => this == areaUse || this == actionFail;
}

/// What can be said about an event. Each means the same wherever it is used.
enum Property {
  area,
  boards,
  corrections,
  cycle,
  daysOfUse,
  decision,
  download,
  end,
  games,
  hasClock,
  isOwn,
  isSolved,
  item,
  kind,
  level,
  minutes,
  moves,
  opponent,
  opponentLevel,
  outcome,
  part,
  place,
  problem,
  result,
  score,
  source,
  start,
  way;

  /// As PostHog knows it.
  String get key => inSnakeCase(name);

  /// All that it can be. An [Event] says nothing else, so whoever reads this knows everything that can ever
  /// be sent about an event.
  Set<Object> get allowed => switch (this) {
    area => namesOf(Area.values),
    boards => _boards.names,
    corrections => _corrections.names,
    cycle => _cycles.names,
    daysOfUse => _days.names,
    decision => {for (final status in PuzzleStatus.values) status._decision},
    download => namesOf(Download.values),
    end => namesOf(RunEnd.values),
    games => {for (final mark in Event.analysisMarks) '$mark'},
    hasClock || isOwn || isSolved => const {true, false},
    item => namesOf(Item.values),
    // What the user does with a repertoire is not counted.
    kind => {
      ...namesOf(TrainingKind.values),
      ...namesOf(RunKind.values),
      _woodpecker,
      _spaced,
    }..remove(TrainingKind.repertoire.name),
    level => _ratings.names,
    minutes => {for (final mark in Event.visitMarks) '$mark'},
    moves => _moves.names,
    opponent => {'maia', 'stockfish', ...namesOf(Character.values), ...namesOf(Classic.values)},
    opponentLevel => {..._ratings.names, for (var level = 1; level <= 8; level++) '$level'},
    outcome => namesOf(DownloadOutcome.values),
    part => {...namesOf(Part.values), ...namesOf(GameSite.values)},
    place => namesOf(ExercisePlace.values),
    problem => {
      ...namesOf(OnlineProblem.values),
      ...namesOf(DownloadProblem.values),
      ...namesOf(UpdateProblem.values),
      'failed',
    },
    result => namesOf(GameResult.values),
    score => _scores.names,
    source => {...namesOf(GameSite.values), 'file'},
    start => namesOf(GameStart.values),
    way => namesOf(LearnWay.values),
  };
}

/// A part of the app. It is used when its page is open, unless it says something else.
enum Area {
  board,

  /// The engine has looked at a position on the board.
  engine,

  /// The page of a player, or a game.
  games,
  insights,
  puzzles,
  streak,
  storm,
  woodpecker,
  spaced,
  mistakes,
  openings,
  traps,
  ownPuzzles,
  studies,

  /// The page that finds boards in pictures.
  scan,

  /// A sheet with exercises.
  sheets,

  /// There is a game against the computer.
  play,

  /// A game of a book is open.
  books,

  /// A book with pages is open: a PDF or an ePub.
  documents,

  /// Something about the look of the app or the board was chosen.
  look,
}

enum DownloadOutcome { done, failed, cancelled, refused }

/// What can fail, besides the sites that have games.
enum Part { download, engine, maia, update, storage, feedback }

/// What can be removed, or brought back.
enum Item { player, opening, game, ownPuzzle }

enum GameStart { ordinary, chess960, position }

enum GameResult { won, lost, drawn, unfinished }

enum ExercisePlace { training, report }

enum LearnWay { button, menu }

/// The computer as an opponent, and how strong it is: a range of ratings, or one of the levels of a program.
final class CountedOpponent {
  CountedOpponent.maia(int rating) : this._('maia', _ratings.of(rating));

  CountedOpponent.character(Character character, int rating)
    : this._(nameOf(character), _ratings.of(rating));

  CountedOpponent.classic(Classic classic, int level) : this._(nameOf(classic), '$level');

  CountedOpponent.stockfish(int level) : this._('stockfish', '$level');

  const CountedOpponent._(this._name, this._level);

  final String _name;
  final String _level;
}

/// Something that has happened.
///
/// There is a constructor for everything that can be counted. They take numbers, yes or no, and names from
/// the code, and none of them takes a text. **That must stay so.** It is how we know that no name of anybody,
/// no game, no search and no message ever gets into the statistics. Numbers become ranges, so that they fit
/// many people.
final class Event {
  /// The user has had the app for so many [days].
  Event.visitStart({required int days})
    : this._(EventKind.visitStart, {Property.daysOfUse: _days.of(days)});

  /// The user has been in the app for this many [minutes], one of the [visitMarks].
  Event.visitContinue(int minutes)
    : this._(EventKind.visitContinue, {Property.minutes: '$minutes'});

  Event.areaUse(Area area) : this._(EventKind.areaUse, {Property.area: nameOf(area)});

  Event.downloadFinish(Download download, DownloadOutcome outcome)
    : this._(EventKind.downloadFinish, {
        Property.download: nameOf(download),
        Property.outcome: nameOf(outcome),
      });

  Event.downloadFail(DownloadProblem problem) : this._fail(Part.download, problem);

  /// A site did not give what the user asked it for.
  Event.siteFail(GameSite site, OnlineProblem problem) : this._fail(site, problem);

  Event.updateFail(UpdateProblem problem) : this._fail(Part.update, problem);

  Event.feedbackFail(OnlineProblem problem) : this._fail(Part.feedback, problem);

  /// The [part] knows no kinds of problems.
  Event.fail(Part part) : this._fail(part, null);

  Event.itemRemove(Item item) : this._(EventKind.itemRemove, {Property.item: nameOf(item)});

  Event.changeUndo(Item item) : this._(EventKind.changeUndo, {Property.item: nameOf(item)});

  /// There are games from a player on a new [site], or from a file if that is null.
  Event.sourceAdd(GameSite? site)
    : this._(EventKind.sourceAdd, {Property.source: site == null ? 'file' : nameOf(site)});

  /// The user has said that they are a player on this [site], or in games from files.
  Event.playerClaim(GameSite? site)
    : this._(EventKind.playerClaim, {Property.source: site == null ? 'file' : nameOf(site)});

  /// So many [games] have been analysed since the app was started, one of the [analysisMarks].
  Event.analysisFinish(int games) : this._(EventKind.analysisFinish, {Property.games: '$games'});

  Event.reportOpen({required bool isOwn}) : this._(EventKind.reportOpen, {Property.isOwn: isOwn});

  Event.practiceStart() : this._(EventKind.practiceStart);

  Event.gameStart(CountedOpponent opponent, {required GameStart start, required bool hasClock})
    : this._(EventKind.gameStart, {
        Property.opponent: opponent._name,
        Property.opponentLevel: opponent._level,
        Property.start: nameOf(start),
        Property.hasClock: hasClock,
      });

  /// The [moves] are those of both sides.
  Event.gameFinish(CountedOpponent opponent, {required GameResult result, required int moves})
    : this._(EventKind.gameFinish, {
        Property.opponent: opponent._name,
        Property.opponentLevel: opponent._level,
        Property.result: nameOf(result),
        Property.moves: _moves.of(moves),
      });

  /// Only a puzzle has a [rating].
  Event.exerciseFinish(
    TrainingKind kind, {
    required bool isSolved,
    int? rating,
    ExercisePlace place = ExercisePlace.training,
  }) : this._(EventKind.exerciseFinish, {
         Property.kind: nameOf(kind),
         Property.isSolved: isSolved,
         if (rating != null) Property.level: _ratings.of(rating),
         Property.place: nameOf(place),
       });

  /// A puzzle in a set that comes again and again.
  Event.woodpeckerPuzzle({required bool isSolved, required int rating})
    : this._ofSet(_woodpecker, isSolved: isSolved, rating: rating);

  /// A puzzle in a set of which each comes back when it is due.
  Event.spacedPuzzle({required bool isSolved, required int rating})
    : this._ofSet(_spaced, isSolved: isSolved, rating: rating);

  Event._ofSet(String kind, {required bool isSolved, required int rating})
    : this._(EventKind.exerciseFinish, {
        Property.kind: kind,
        Property.isSolved: isSolved,
        Property.level: _ratings.of(rating),
        Property.place: nameOf(ExercisePlace.training),
      });

  /// Somebody is through with the cycle of a set that has this [number].
  Event.cycleFinish(int number)
    : this._(EventKind.cycleFinish, {Property.cycle: _cycles.of(number)});

  Event.runFinish(RunKind kind, {required int score, required RunEnd end})
    : this._(EventKind.runFinish, {
        Property.kind: nameOf(kind),
        Property.score: _scores.of(score),
        Property.end: nameOf(end),
      });

  Event.openingLearn(LearnWay way) : this._(EventKind.openingLearn, {Property.way: nameOf(way)});

  Event.puzzleDecide(PuzzleStatus status)
    : this._(EventKind.puzzleDecide, {Property.decision: status._decision});

  /// So many [boards] were found in what the user gave RookLab to look at.
  Event.pictureRead({required int boards})
    : this._(EventKind.pictureRead, {Property.boards: _boards.of(boards)});

  /// The user has done something with a position from a picture, after changing so many squares of it.
  Event.positionUse({required int corrections})
    : this._(EventKind.positionUse, {Property.corrections: _corrections.of(corrections)});

  Event.feedbackOpen() : this._(EventKind.feedbackOpen);

  Event.feedbackSend() : this._(EventKind.feedbackSend);

  Event._fail(Enum part, Enum? problem)
    : this._(EventKind.actionFail, {
        Property.part: nameOf(part),
        Property.problem: problem == null ? 'failed' : nameOf(problem),
      });

  Event._(this.kind, [this._facts = const {}])
    : assert(
        _facts.entries.every(
          (it) => kind.properties.contains(it.key) && it.key.allowed.contains(it.value),
        ),
        'STATISTICS.md does not allow $_facts for ${kind.key}',
      );

  /// After how many minutes a visit is counted again. So we know about how long visits are, but not exactly.
  static const visitMarks = [1, 5, 15, 60];

  /// After how many games.
  static const analysisMarks = [1, 10, 100];

  final EventKind kind;
  final Map<Property, Object> _facts;

  Map<String, Object> toJson() => {
    for (final MapEntry(:key, :value) in _facts.entries) key.key: value,
  };

  @override
  String toString() => '${kind.key} ${toJson()}';
}

extension on PuzzleStatus {
  /// What the user has done with the puzzle, in the words of the buttons.
  String get _decision => switch (this) {
    PuzzleStatus.ready => 'review',
    PuzzleStatus.published => 'keep',
    PuzzleStatus.blocked => 'leave_out',
  };
}

/// The kind of an exercise that is not among the [TrainingKind]s, because it has a table of its own.
const _woodpecker = 'woodpecker';
const _spaced = 'spaced';

const _boards = _Ranges([0, 1, 2]);
const _corrections = _Ranges([0, 1, 2, 5]);
const _cycles = _Ranges([1, 2, 3, 4, 5, 6, 7, 8]);
const _days = _Ranges([0, 1, 7, 30]);
const _moves = _Ranges([0, 10, 30, 60]);
const _ratings = _Ranges([0, 1000, 1400, 1800, 2200]);
const _scores = _Ranges([0, 5, 10, 20, 40]);

/// Ranges of numbers, such as `0-9`, `10-29` and `30+`.
final class _Ranges {
  const _Ranges(this._starts);

  /// The first number of each.
  final List<int> _starts;

  Set<String> get names => {for (final start in _starts) of(start)};

  String of(int number) {
    final start = _starts.lastWhere((start) => start <= number, orElse: () => _starts.first);
    final next = _starts.where((other) => other > start).firstOrNull;
    if (next == null) return '$start+';
    return next == start + 1 ? '$start' : '$start-${next - 1}';
  }
}
