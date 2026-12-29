import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/online/online_game.dart';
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
  statisticsAllow('app:statistics_allow', {
    Property.askedAfter,
    Property.progress,
    Property.daysOfUse,
  }),
  visitStart('app:visit_start'),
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
  openingLearn('training:opening_learn', {Property.way}),
  puzzleDecide('training:puzzle_decide', {Property.decision}),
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
  askedAfter,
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
  progress,
  result,
  score,
  source,
  start,
  way;

  /// As PostHog knows it.
  String get key => _inSnakeCase(name);

  /// All that it can be. An [Event] says nothing else, so whoever reads this knows everything that can ever
  /// be sent about an event.
  Set<Object> get allowed => switch (this) {
    area => _names(Area.values),
    askedAfter => {..._names(Area.values), 'settings'},
    daysOfUse => _days.names,
    decision => {for (final status in PuzzleStatus.values) status._decision},
    download => _names(Download.values),
    end => _names(RunEnd.values),
    games => {for (final mark in Event.analysisMarks) '$mark'},
    hasClock || isOwn || isSolved => const {true, false},
    item => _names(Item.values),
    kind => {..._names(TrainingKind.values), ..._names(RunKind.values)},
    level => _ratings.names,
    minutes => {for (final mark in Event.visitMarks) '$mark'},
    moves => _moves.names,
    opponent => {'maia', 'stockfish', ..._names(Character.values), ..._names(Classic.values)},
    opponentLevel => {..._ratings.names, for (var level = 1; level <= 8; level++) '$level'},
    outcome => _names(DownloadOutcome.values),
    part => {..._names(Part.values), ..._names(GameSite.values)},
    place => _names(ExercisePlace.values),
    problem => {
      ..._names(OnlineProblem.values),
      ..._names(DownloadProblem.values),
      ..._names(UpdateProblem.values),
      'failed',
    },
    progress => _names(Progress.values),
    result => _names(GameResult.values),
    score => _scores.names,
    source => {..._names(GameSite.values), 'file'},
    start => _names(GameStart.values),
    way => _names(LearnWay.values),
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
  mistakes,
  openings,
  traps,
  ownPuzzles,

  /// There is a game against the computer.
  play,

  /// A game of a book is open.
  books,

  /// Something about the look of the app or the board was chosen.
  look,
}

/// How far somebody has come. Each of these includes those before it.
enum Progress { nothing, games, analysis, report, practice }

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
    : this._(_inSnakeCase(character.name), _ratings.of(rating));

  CountedOpponent.classic(Classic classic, int level)
    : this._(_inSnakeCase(classic.name), '$level');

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
  /// The user has agreed to being counted, in the area [after] which they were asked. Null if they have done
  /// it in the settings.
  Event.statisticsAllow({required Area? after, required Progress progress, required int days})
    : this._(EventKind.statisticsAllow, {
        Property.askedAfter: after == null ? 'settings' : _inSnakeCase(after.name),
        Property.progress: _inSnakeCase(progress.name),
        Property.daysOfUse: _days.of(days),
      });

  Event.visitStart() : this._(EventKind.visitStart);

  /// The app has been open for this many [minutes], one of the [visitMarks].
  Event.visitContinue(int minutes)
    : this._(EventKind.visitContinue, {Property.minutes: '$minutes'});

  Event.areaUse(Area area) : this._(EventKind.areaUse, {Property.area: _inSnakeCase(area.name)});

  Event.downloadFinish(Download download, DownloadOutcome outcome)
    : this._(EventKind.downloadFinish, {
        Property.download: _inSnakeCase(download.name),
        Property.outcome: _inSnakeCase(outcome.name),
      });

  Event.downloadFail(DownloadProblem problem) : this._fail(Part.download, problem);

  /// A site did not give what the user asked it for.
  Event.siteFail(GameSite site, OnlineProblem problem) : this._fail(site, problem);

  Event.updateFail(UpdateProblem problem) : this._fail(Part.update, problem);

  Event.feedbackFail(OnlineProblem problem) : this._fail(Part.feedback, problem);

  /// The [part] knows no kinds of problems.
  Event.fail(Part part) : this._fail(part, null);

  Event.itemRemove(Item item)
    : this._(EventKind.itemRemove, {Property.item: _inSnakeCase(item.name)});

  Event.changeUndo(Item item)
    : this._(EventKind.changeUndo, {Property.item: _inSnakeCase(item.name)});

  /// There are games from a player on a new [site], or from a file if that is null.
  Event.sourceAdd(GameSite? site)
    : this._(EventKind.sourceAdd, {
        Property.source: site == null ? 'file' : _inSnakeCase(site.name),
      });

  /// The user has said that they are a player on this [site].
  Event.playerClaim(GameSite site)
    : this._(EventKind.playerClaim, {Property.source: _inSnakeCase(site.name)});

  /// So many [games] have been analysed since the app was started, one of the [analysisMarks].
  Event.analysisFinish(int games) : this._(EventKind.analysisFinish, {Property.games: '$games'});

  Event.reportOpen({required bool isOwn}) : this._(EventKind.reportOpen, {Property.isOwn: isOwn});

  Event.practiceStart() : this._(EventKind.practiceStart);

  Event.gameStart(CountedOpponent opponent, {required GameStart start, required bool hasClock})
    : this._(EventKind.gameStart, {
        Property.opponent: opponent._name,
        Property.opponentLevel: opponent._level,
        Property.start: _inSnakeCase(start.name),
        Property.hasClock: hasClock,
      });

  /// The [moves] are those of both sides.
  Event.gameFinish(CountedOpponent opponent, {required GameResult result, required int moves})
    : this._(EventKind.gameFinish, {
        Property.opponent: opponent._name,
        Property.opponentLevel: opponent._level,
        Property.result: _inSnakeCase(result.name),
        Property.moves: _moves.of(moves),
      });

  /// Only a puzzle has a [rating].
  Event.exerciseFinish(
    TrainingKind kind, {
    required bool isSolved,
    int? rating,
    ExercisePlace place = ExercisePlace.training,
  }) : this._(EventKind.exerciseFinish, {
         Property.kind: _inSnakeCase(kind.name),
         Property.isSolved: isSolved,
         if (rating != null) Property.level: _ratings.of(rating),
         Property.place: _inSnakeCase(place.name),
       });

  Event.runFinish(RunKind kind, {required int score, required RunEnd end})
    : this._(EventKind.runFinish, {
        Property.kind: _inSnakeCase(kind.name),
        Property.score: _scores.of(score),
        Property.end: _inSnakeCase(end.name),
      });

  Event.openingLearn(LearnWay way)
    : this._(EventKind.openingLearn, {Property.way: _inSnakeCase(way.name)});

  Event.puzzleDecide(PuzzleStatus status)
    : this._(EventKind.puzzleDecide, {Property.decision: status._decision});

  Event.feedbackOpen() : this._(EventKind.feedbackOpen);

  Event.feedbackSend() : this._(EventKind.feedbackSend);

  Event._fail(Enum part, Enum? problem)
    : this._(EventKind.actionFail, {
        Property.part: _inSnakeCase(part.name),
        Property.problem: problem == null ? 'failed' : _inSnakeCase(problem.name),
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

  /// The part of the app that it is about, if it is about one.
  Area? get area => kind == EventKind.areaUse
      ? Area.values.firstWhere((area) => _inSnakeCase(area.name) == _facts[Property.area])
      : null;

  /// Whether the user has got something out of the app by then.
  bool get isOfUse => switch (kind) {
    EventKind.exerciseFinish || EventKind.runFinish || EventKind.reportOpen => true,
    EventKind.gameFinish => _facts[Property.result] != GameResult.unfinished.name,
    _ => area == Area.engine || area == Area.books,
  };
}

extension on PuzzleStatus {
  /// What the user has done with the puzzle, in the words of the buttons.
  String get _decision => switch (this) {
    PuzzleStatus.ready => 'review',
    PuzzleStatus.published => 'keep',
    PuzzleStatus.blocked => 'leave_out',
  };
}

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

Set<String> _names(Iterable<Enum> values) => {for (final value in values) _inSnakeCase(value.name)};

String _inSnakeCase(String name) =>
    name.replaceAllMapped(RegExp('[A-Z]'), (match) => '_${match[0]!.toLowerCase()}');
