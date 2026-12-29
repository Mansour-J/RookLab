import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/own_puzzles/puzzle_maker.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/storage/setting.dart';
import 'package:rooklab/training/training.dart';

/// Whether games are searched for puzzles without being asked.
///
/// Null until the user has said something about it. Then only games that they have analysed since the app
/// was started are searched: the engine is running for them already. To start it for all the games from
/// before takes a while, so that is up to them.
final findsPuzzlesProvider = SettingProvider<bool?>(
  () => Setting(
    PreferenceKey.findsPuzzles,
    choices: const {'on': true, 'off': false},
    fallback: null,
  ),
);

/// A side of a game that has not been searched yet.
typedef _Search = ({String id, Side side});

final class FinderState {
  const FinderState({
    this.open = const {},
    this.isRunning = false,
    this.done = 0,
    this.total = 0,
    this.hasFailed = false,
  });

  /// The analysed games that have not been searched.
  final Set<String> open;

  final bool isRunning;

  /// How many games have been searched since it began, and how many there are to search in all.
  final int done;
  final int total;

  /// Whether the engine broke down, so that the user has to start it again.
  final bool hasFailed;
}

/// Makes puzzles from analysed games, one game after the other, while the user does something else.
///
/// What has been searched is stored after each game. So it goes on where it was when the app is started
/// again, and no game is searched twice, unless it is analysed again.
final puzzleFinderProvider = NotifierProvider<PuzzleFinder, FinderState>(PuzzleFinder.new);

class PuzzleFinder extends Notifier<FinderState> {
  /// The games that were analysed since the app was started.
  final _fresh = <String>{};

  bool _isRunning = false;

  /// Counts what was to be done and is no more, whether it began with this game or another.
  int _done = 0;

  /// Ends the search that is running, if it is no longer needed.
  Completer<Evaluation?>? _answer;
  StreamSubscription<Evaluation>? _search;

  OwnPuzzleTable get _table => OwnPuzzleTable(ref.read(databaseProvider));

  @override
  FinderState build() {
    ref
      ..onDispose(_stopSearch)
      ..listen(gameLibraryProvider, (_, _) => _look())
      ..listen(knownPlayersProvider, (_, _) => _look())
      ..listen(findsPuzzlesProvider, (_, _) => _look())
      ..listen(isReadyProvider(Download.stockfish), (_, _) => _look())
      ..listen(gameAnalyserProvider, (_, analyser) {
        _fresh.addAll(analyser.waiting);
        // The engine can only do one of the two, and the user waits for the analysis.
        if (analyser.waiting.isNotEmpty) return _stopSearch();
        // An engine that has just analysed a game works again.
        if (state.hasFailed && analyser.failed == null) state = FinderState(open: state.open);
        _look();
      });
    OwnPuzzleTable(ref.watch(databaseProvider)).deleteOrphans();
    scheduleMicrotask(_look);
    return const FinderState();
  }

  /// Searches all games, now and from now on. If the engine is not there, the user is asked about it.
  void start() {
    state = FinderState(open: state.open);
    // This may begin the search already.
    unawaited(ref.read(findsPuzzlesProvider.notifier).select(true));
    _run();
  }

  /// Searches nothing any more until the user wants it.
  void stop() {
    unawaited(ref.read(findsPuzzlesProvider.notifier).select(false));
    _stopSearch();
  }

  List<_Search> _open() {
    final searched = _table.readSearched();
    final players = ref.read(knownPlayersProvider);
    return [
      for (final row in ref.read(gameLibraryProvider))
        if (row.isAnalysed)
          for (final side in {for (final it in sidesIn(row, players)) it.side})
            if (!searched.contains((row.id, side.name))) (id: row.id, side: side),
    ];
  }

  bool _isWanted(_Search search) => switch (ref.read(findsPuzzlesProvider)) {
    true => true,
    null => _fresh.contains(search.id),
    false => false,
  };

  /// Finds out what there is to do, and does it if that needs nothing from the user.
  void _look() {
    if (!ref.mounted) return;
    final open = _open();
    _tell(open);
    final isPossible =
        !state.hasFailed &&
        ref.read(isReadyProvider(Download.stockfish)) &&
        ref.read(gameAnalyserProvider).waiting.isEmpty;
    if (isPossible && !_isRunning && open.any(_isWanted)) _run();
  }

  void _tell(List<_Search> open, {bool hasFailed = false}) {
    final wanted = {
      for (final search in open)
        if (_isWanted(search)) search.id,
    };
    state = FinderState(
      open: {for (final search in open) search.id},
      isRunning: _isRunning && wanted.isNotEmpty,
      done: _done,
      total: _done + wanted.length,
      hasFailed: hasFailed || state.hasFailed && wanted.isNotEmpty,
    );
  }

  void _stopSearch() {
    unawaited(_search?.cancel());
    _search = null;
    if (_answer case final answer? when !answer.isCompleted) answer.complete(null);
  }

  void _run() {
    if (!_isRunning) unawaited(_searchAll());
  }

  Future<void> _searchAll() async {
    _isRunning = true;
    _done = 0;
    // The engine runs for as long as this listens to it.
    final engine = ref.listen(engineProvider, (_, _) {});
    // The user may have said no to the download before, but now they want something.
    if (engine.read().error is MissingDownload) ref.invalidate(engineProvider);
    try {
      while (ref.mounted) {
        final open = _open();
        _tell(open);
        final next = open.where(_isWanted).firstOrNull;
        // It begins again when the analysis is over.
        if (next == null || ref.read(gameAnalyserProvider).waiting.isNotEmpty) break;
        if (await _searchGame(next)) _done++;
      }
    } on _NotNeeded {
      // The next look says what is.
    } on Exception catch (error) {
      if (ref.mounted) {
        if (error is MissingDownload) {
          unawaited(ref.read(findsPuzzlesProvider.notifier).select(false));
        } else {
          state = FinderState(open: state.open, hasFailed: true);
          ref.invalidate(engineProvider);
        }
      }
    } finally {
      engine.close();
      _isRunning = false;
      if (ref.mounted) scheduleMicrotask(_look);
    }
  }

  /// Returns whether the game is done. It is not if it was changed in the meantime.
  Future<bool> _searchGame(_Search search) async {
    final (:id, :side) = search;
    final library = ref.read(gameLibraryProvider.notifier);
    final stored = library.read(id);
    if (stored == null) return false;
    final (:row, :game, :analysis) = stored;
    final found = <MissedPuzzle>[];
    // Without an analysis that can be read there is nothing to find, now or later.
    if (analysis != null) {
      final report = GameReport(game, analysis);
      final maker = PuzzleMaker(
        (start, moves, {required lines, required depth}) =>
            _ask(search, start, moves, lines: lines, depth: depth),
      );
      for (final ply in missedChances(game, report, side)) {
        try {
          if (await maker.make(game, report, ply) case final puzzle?) found.add(puzzle);
        } on PlayException catch (error, stackTrace) {
          // One line that makes no sense is no reason to do without the others.
          reportStorageError(error, stackTrace, 'while making a puzzle');
        }
      }
      if (!ref.mounted) throw const _NotNeeded();
      final now = library.read(id);
      if (now?.analysis?.write() != analysis.write()) return false;
    }
    _table.setFound(id, side.name, [
      for (final puzzle in found) storedPuzzle(puzzle, row, side),
    ], now: ref.read(clockProvider)());
    if (found.isNotEmpty) ref.read(ownPuzzlesProvider.notifier).refresh();
    return true;
  }

  bool _isNeeded(_Search search) =>
      ref.mounted &&
      ref.read(gameAnalyserProvider).waiting.isEmpty &&
      _isWanted(search) &&
      ref.read(gameLibraryProvider.notifier).row(search.id) != null;

  Future<List<EngineLine>> _ask(
    _Search search,
    Position start,
    List<Move> moves, {
    required int lines,
    required int depth,
  }) async {
    final task = EngineTask.analysis(
      ref.read(thriftProvider)(EngineLimit(depth: depth)),
      start: start,
      moves: moves,
      position: moves.fold(start, (position, move) => position.play(move)),
      lines: lines,
    );
    while (_isNeeded(search)) {
      final engine = await ref.read(engineProvider.future);
      if (!_isNeeded(search)) break;
      Evaluation? last;
      final answer = _answer = Completer<Evaluation?>();
      _search = engine
          .analyse(task, inBackground: true)
          .listen(
            (evaluation) => last = evaluation,
            onError: answer.completeError,
            onDone: () {
              if (!answer.isCompleted) answer.complete(last);
            },
            cancelOnError: true,
          );
      final evaluation = await answer.future;
      _search = null;
      if (!_isNeeded(search)) break;
      // The settings of the engine have changed, and there is a new one.
      final current = ref.read(engineProvider);
      if (current.isLoading || !identical(current.value, engine)) continue;
      if (evaluation == null) throw const FormatException('The engine has nothing to say');
      return evaluation.lines;
    }
    throw const _NotNeeded();
  }
}

/// The game was deleted, the user wants to stop, or the engine has something else to do.
class _NotNeeded implements Exception {
  const _NotNeeded();
}
