import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/exercise.dart';

/// Lets the user play on from the first position of a study, until they have reached its goal or can no longer reach it.
///
/// Give it another key for another study.
class GoalExercise extends ConsumerStatefulWidget {
  const GoalExercise({
    super.key,
    required this.study,
    this.subtitle,
    required this.progress,
    required this.onFinished,
    required this.nextLabel,
    required this.onNext,
    required this.onClose,
  });

  final Study study;
  final String? subtitle;
  final ExerciseProgress progress;

  /// Called once, with how the first attempt went.
  final ValueChanged<ExerciseOutcome> onFinished;

  final String nextLabel;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  ConsumerState<GoalExercise> createState() => _GoalExerciseState();
}

/// How it stands.
enum _State {
  open,
  reached,

  /// A move has thrown it away.
  slipped,

  /// There is no move left for a checkmate.
  late,

  /// The game has ended in another way.
  over,

  /// There is no engine to play against.
  broken;

  bool get isMissed => this == slipped || this == late || this == over;
}

class _GoalExerciseState extends ConsumerState<GoalExercise> {
  late Game _game = Game(widget.study.game.start.position);
  var _state = _State.open;
  bool _isThinking = false;

  /// What the engine would play now, if the user wanted to know.
  Move? _hint;
  bool _hasHelp = false;
  bool _isFinished = false;

  /// From which chances on the goal is reached, and below which it is out of reach. In between, there is still something
  /// to play for. A win begins at about two and a half pawns, and is gone when nobody is better. Somebody who is a pawn
  /// behind can still hold.
  static ({double reached, double lost}) _limitsOf(GoalAim aim) => switch (aim) {
    GoalAim.mate || GoalAim.win => (reached: 0.7, lost: 0.51),
    GoalAim.hold => (reached: 0.38, lost: 0.2),
  };

  /// Nobody wants to wait longer for an answer.
  static const _limit = (depth: 18, time: Duration(milliseconds: 1200));

  Side get _side => widget.study.side;
  StudyGoal get _goal => widget.study.goal;
  bool get _isUsersTurn => _state == _State.open && !_isThinking && _game.position.turn == _side;
  int get _ownMoves => _game.moves.where((move) => move.side == _side).length;

  @override
  void initState() {
    super.initState();
    // Otherwise it would start anew for every move.
    ref.listenManual(engineProvider, (_, _) {});
    if (_game.position.turn != _side) unawaited(_answer());
  }

  Future<Evaluation?> _ask(Game game) async {
    while (mounted && identical(game, _game)) {
      final engine = await ref.read(engineProvider.future);
      if (!mounted || !identical(game, _game)) break;
      final evaluation = await engine.evaluate(
        EngineTask(
          start: game.start.position,
          moves: game.moves.map((node) => node.move),
          position: game.position,
          lines: 1,
          depth: _limit.depth,
          time: _limit.time,
        ),
      );
      if (evaluation != null) return evaluation;
      // Something else came in between.
      await engine.whenFree();
      await Future<void>.delayed(Duration.zero);
    }
    return null;
  }

  double _chances(Score score) =>
      _side == Side.white ? score.winningChances : 1 - score.winningChances;

  void _play(Move move) {
    setState(() {
      _game = _game.play(move);
      _hint = null;
    });
    _judgeEnd();
    if (_state == _State.open) unawaited(_answer());
  }

  /// Whether the board alone says how it went.
  void _judgeEnd() {
    if (_game.status case GameOver(:final winner)) {
      final isReached = winner == _side || winner == null && _goal.aim == GoalAim.hold;
      _end(isReached ? _State.reached : _State.over);
    } else if (_goal.aim == GoalAim.mate &&
        _ownMoves >= _goal.moves &&
        _game.position.turn != _side) {
      _end(_State.late);
    }
  }

  /// The computer looks at what the user has played, and answers.
  Future<void> _answer() async {
    final game = _game;
    setState(() => _isThinking = true);
    Evaluation? evaluation;
    try {
      evaluation = await _ask(game);
    } on Exception {
      if (mounted) setState(() => _state = _State.broken);
      return;
    }
    if (evaluation == null || !mounted || !identical(game, _game)) return;
    final chances = _chances(evaluation.best.score);
    final (:reached, :lost) = _limitsOf(_goal.aim);
    setState(() => _isThinking = false);
    // The user has not done anything yet if the computer begins.
    if (_ownMoves > 0) {
      final isLast = _goal.aim != GoalAim.mate && _ownMoves >= _goal.moves;
      if (chances < (isLast ? reached : lost)) return _end(_State.slipped);
      if (isLast) return _end(_State.reached);
    }
    setState(() => _game = game.play(evaluation!.best.moves.first));
    _judgeEnd();
  }

  void _end(_State state) {
    setState(() {
      _state = state;
      _isThinking = false;
    });
    ref.read(signalsProvider).give(state == _State.reached ? Signal.solved : Signal.wrong);
    if (_isFinished) return;
    _isFinished = true;
    widget.onFinished(switch (null) {
      _ when state != _State.reached => ExerciseOutcome.missed,
      _ when _hasHelp => ExerciseOutcome.helped,
      _ => ExerciseOutcome.found,
    });
  }

  Future<void> _showHint() async {
    final game = _game;
    setState(() => _hasHelp = true);
    try {
      final evaluation = await _ask(game);
      if (mounted && identical(game, _game)) {
        setState(() => _hint = evaluation?.best.moves.first);
      }
    } on Exception {
      if (mounted) setState(() => _state = _State.broken);
    }
  }

  void _goBack({required bool toStart}) {
    setState(() {
      _game = toStart ? Game(_game.start.position) : _game.back();
      _state = _State.open;
      _isThinking = false;
      _hint = null;
    });
    if (_game.position.turn != _side) unawaited(_answer());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final last = _game.moves.lastOrNull;
    final isDone = _state != _State.open;
    final question = switch (_goal.aim) {
      GoalAim.mate => l10n.studyGoalMate(_goal.moves),
      GoalAim.win => l10n.studyGoalWin(_goal.moves),
      GoalAim.hold => l10n.studyGoalHold(_goal.moves),
    };
    final (icon, color, text) = switch (_state) {
      _State.reached => (
        _hasHelp ? Icons.check_circle : Icons.star,
        colors.goodMove,
        _hasHelp ? l10n.studyGoalReachedHelped : l10n.studyGoalReached,
      ),
      _State.slipped => (Icons.cancel, colors.blunder, l10n.studyGoalSlipped),
      _State.late => (Icons.cancel, colors.blunder, l10n.studyGoalLate),
      _State.over => (Icons.cancel, colors.blunder, l10n.studyGoalOver),
      _State.broken => (Icons.error_outline, colors.error, l10n.studyGoalNeedsEngine),
      _State.open => switch (_hint) {
        final hint? => (Icons.lightbulb, colors.primary, pieceHint(l10n, _game.position, hint)),
        null => (null, null, question),
      },
    };
    final move = last == null || _state == _State.open || _state == _State.broken ? null : last;
    return ExerciseLayout(
      title: widget.study.name,
      subtitle: widget.subtitle,
      progress: widget.progress,
      closeLabel: l10n.stopTraining,
      onClose: widget.onClose,
      game: _game,
      orientation: _side,
      onMove: _isUsersTurn ? _play : null,
      mainButton: isDone ? (label: widget.nextLabel, onPressed: widget.onNext) : null,
      helpButton: switch (_state) {
        _State.slipped ||
        _State.late => HelpButton(l10n.retry, onPressed: () => _goBack(toStart: false)),
        _State.over => HelpButton(l10n.studyGoalAgain, onPressed: () => _goBack(toStart: true)),
        _State.open when _hint == null => HelpButton(
          l10n.hint,
          icon: Icons.lightbulb_outline,
          onPressed: _isUsersTurn ? () => unawaited(_showHint()) : null,
          isPaused: !_isUsersTurn,
        ),
        _ => null,
      },
      question: [
        ExerciseMessage(
          icon: icon,
          color: color,
          text: move == null ? text : '${move.numberedFigurine}: $text',
          semanticLabel: [?move?.inWords(l10n), text].join(': '),
        ),
        const SizedBox(height: 4),
        // It is always there, so that nothing moves while the computer thinks.
        Text(switch (null) {
          _ when isDone => question,
          _ when _isThinking => l10n.studyGoalThinking,
          _ => l10n.studyGoalMove((_ownMoves + 1).clamp(1, _goal.moves), _goal.moves),
        }, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
      ],
      details: [
        if (isDone)
          ExerciseLink(
            l10n.openOnBoard,
            onPressed: () => ref.read(openOnBoardProvider)(_game, _side),
          ),
      ],
    );
  }
}
