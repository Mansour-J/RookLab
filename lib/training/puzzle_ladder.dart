import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';

/// How many puzzles there are of a difficulty before harder ones come.
typedef LadderStep = ({int lowest, int highest, int count});

/// Ever harder puzzles, for a run of Streak or Storm.
///
/// Reads them a step at a time and well ahead, because the [PuzzleSource] may be a large database and
/// nobody should wait for it in the middle of a run.
class PuzzleLadder {
  /// Puzzles from the [steps], and after the last of them whatever else there is. With a [side], only
  /// those in which that side has to find the moves. The first [climbed] have been done before, and none
  /// is among those [seen].
  PuzzleLadder(
    this._source, {
    required List<LadderStep> steps,
    required this._random,
    this._side,
    int climbed = 0,
    Set<String> seen = const {},
  }) : _steps = _after(climbed, steps),
       _seen = {...seen};

  final PuzzleSource _source;
  final Queue<LadderStep> _steps;
  final math.Random _random;
  final Side? _side;

  /// Every puzzle that was read, so that none comes twice.
  final Set<String> _seen;

  final _ready = Queue<Puzzle>();
  Future<void>? _reading;
  bool _isAtEnd = false;

  /// With fewer than this many left, the next ones are read.
  static const _reserve = 8;

  /// After the last step. No puzzle has a rating outside of these.
  static const LadderStep _anything = (lowest: 0, highest: 4000, count: 20);

  /// About half of the puzzles are for the other side, so this asks for more than it needs.
  static const _forOneSide = 3;

  static Queue<LadderStep> _after(int climbed, List<LadderStep> steps) {
    final left = Queue<LadderStep>();
    for (final (:lowest, :highest, :count) in steps) {
      if (climbed < count) left.add((lowest: lowest, highest: highest, count: count - climbed));
      climbed = math.max(0, climbed - count);
    }
    return left;
  }

  /// The next puzzle, or null when there are no more.
  Future<Puzzle?> next() async {
    while (_ready.isEmpty && !_isAtEnd) {
      await _read();
    }
    if (_ready.isEmpty) return null;
    final puzzle = _ready.removeFirst();
    if (_ready.length < _reserve && !_isAtEnd) unawaited(_read());
    return puzzle;
  }

  Future<void> _read() => _reading ??= _readStep().whenComplete(() => _reading = null);

  Future<void> _readStep() async {
    final step = _steps.isEmpty ? _anything : _steps.removeFirst();
    final found = <Puzzle>[];
    try {
      while (found.length < step.count) {
        final missing = step.count - found.length;
        final puzzles = await _source.choose(
          lowest: step.lowest,
          highest: step.highest,
          count: _side == null ? missing : missing * _forOneSide,
          random: _random,
          except: _seen,
        );
        if (puzzles.isEmpty) break;
        for (final puzzle in puzzles) {
          if (found.length == step.count) break;
          _seen.add(puzzle.id);
          if (_side == null || puzzle.start().side == _side) found.add(puzzle);
        }
      }
    } on Object catch (error, stackTrace) {
      // The run goes on with what there is. Asking again would most likely fail again.
      reportStorageError(error, stackTrace, 'while reading puzzles');
      _isAtEnd = true;
    }
    if (step == _anything && found.isEmpty) _isAtEnd = true;
    _ready.addAll(found..sort((a, b) => a.rating.compareTo(b.rating)));
  }
}
