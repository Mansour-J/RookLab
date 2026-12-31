import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/explanation_words.dart';
import 'package:rooklab/exercises/move_answers.dart';
import 'package:rooklab/exercises/report_page.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/insights/explanation.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/library/move_judge.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/marks/marks_on_board.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/training/exercise.dart';

/// A mistake for which the user looks for something better.
typedef PracticeMoment = ({
  ReviewedMove move,

  /// When the engine stopped thinking about a position in the analysis that calls this a mistake.
  EngineLimit limit,

  /// The game it is from, and its name.
  String gameId,
  String title,

  /// After how many moves of the game the mistake is on the board.
  int ply,

  /// The side that the user played, if it was their game.
  Side? user,
});

/// Puts the user back to where they went wrong, one mistake after the other.
class PracticeView extends StatefulWidget {
  const PracticeView({
    super.key,
    required this.moments,
    this.title,
    this.progress,
    this.later = 0,
    this.onFinished,
    this.lastLabel,
    this.onThrough,
    this.onShowInGame,
    required this.onClose,
  });

  final List<PracticeMoment> moments;

  /// What they are together. Null if the name of the game says enough.
  final String? title;

  /// How far the user is, if they are part of something larger.
  final ExerciseProgress? progress;

  /// How many there are after these.
  final int later;

  /// Called once for each of the [moments], with how it went.
  final void Function(int index, ExerciseOutcome outcome)? onFinished;

  /// What the button after the last one says, and does instead of [onClose].
  final String? lastLabel;
  final VoidCallback? onThrough;

  /// Shows a mistake in its game. Null if the report has to be opened on top of this for that.
  final ValueChanged<PracticeMoment>? onShowInGame;

  final VoidCallback onClose;

  @override
  State<PracticeView> createState() => _PracticeViewState();
}

class _PracticeViewState extends State<PracticeView> {
  int _index = 0;

  /// Whether the user found a good move without help for each that is done, however many attempts it took.
  final _results = <bool>[];

  void _finish(ExerciseOutcome outcome, {required bool isFound}) {
    setState(() => _results.add(isFound));
    widget.onFinished?.call(_index, outcome);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final PracticeView(:moments, :title, :lastLabel, :onThrough, :onClose) = widget;
    final isLast = _index == moments.length - 1;
    return _Practice(
      key: ValueKey(_index),
      moment: moments[_index],
      title: title,
      progress:
          widget.progress ??
          ExerciseProgress(
            title: l10n.inThisTraining,
            number: _index + 1,
            count: moments.length,
            results: [..._results],
            later: widget.later,
          ),
      onFinished: _finish,
      nextLabel: isLast ? lastLabel ?? l10n.finish : l10n.nextOne,
      onNext: isLast ? onThrough ?? onClose : () => setState(() => _index++),
      onShowInGame: widget.onShowInGame,
      onClose: onClose,
    );
  }
}

class _Practice extends ConsumerStatefulWidget {
  const _Practice({
    super.key,
    required this.moment,
    required this.title,
    required this.progress,
    required this.onFinished,
    required this.nextLabel,
    required this.onNext,
    required this.onShowInGame,
    required this.onClose,
  });

  final PracticeMoment moment;
  final String? title;
  final ExerciseProgress progress;

  final void Function(ExerciseOutcome outcome, {required bool isFound}) onFinished;
  final String nextLabel;
  final VoidCallback onNext;
  final ValueChanged<PracticeMoment>? onShowInGame;
  final VoidCallback onClose;

  @override
  ConsumerState<_Practice> createState() => _PracticeState();
}

class _PracticeState extends ConsumerState<_Practice> {
  late Game _game = Game(_move.positionBefore);
  Verdict? _verdict;
  bool _isChecking = false;
  bool _isRevealed = false;
  bool _hasFailed = false;
  bool _isHinted = false;

  ReviewedMove get _move => widget.moment.move;

  /// Whether the user has seen a good move.
  bool get _isDone => _isRevealed || _verdict == Verdict.best || _verdict == Verdict.good;

  MoveNode get _best => Game(_move.positionBefore).play(_move.before.line.first).moves.single;

  Future<void> _attempt(Move move) async {
    final game = _game.toStart().play(move);
    setState(() {
      _game = game;
      _isChecking = true;
    });
    final verdict = game.moves.last.move == _move.node.move
        ? Verdict.wrong
        : await ref
              .read(moveJudgeProvider)
              .judge(
                game,
                before: _move.before,
                limit: widget.moment.limit,
                // The user may have asked for the answer in the meantime.
                isNeeded: () => mounted && identical(_game, game),
              );
    if (!mounted || !identical(_game, game) || verdict == null) return;
    setState(() {
      _isChecking = false;
      _verdict = verdict;
    });
    final isWrong = verdict == Verdict.wrong;
    ref.read(signalsProvider).give(isWrong ? Signal.wrong : Signal.solved);
    if (isWrong) {
      _hasFailed = true;
    } else {
      widget.onFinished(switch (null) {
        _ when _hasFailed => ExerciseOutcome.missed,
        _ when _isHinted => ExerciseOutcome.helped,
        _ => ExerciseOutcome.found,
      }, isFound: !_isHinted);
    }
  }

  void _tryAgain() => setState(() {
    _game = _game.toStart();
    _verdict = null;
  });

  void _hint() => setState(() {
    // Whatever the engine is still thinking about.
    _game = Game(_move.positionBefore);
    _verdict = null;
    _isChecking = false;
    _isHinted = true;
  });

  void _reveal() {
    setState(() {
      _game = Game(_move.positionBefore).play(_move.before.line.first);
      _verdict = null;
      _isChecking = false;
      _isRevealed = true;
    });
    widget.onFinished(ExerciseOutcome.missed, isFound: false);
  }

  void _showInGame() {
    final moment = widget.moment;
    if (widget.onShowInGame case final show?) return show(moment);
    showInGame(context, ref, moment.gameId, ply: moment.ply);
  }

  /// What the user or somebody else played instead, and what came next.
  String _inGame(AppLocalizations l10n, String Function(MoveNode move) nameOf, String played) {
    final side = _move.node.side;
    return [
      side == widget.moment.user ? l10n.youPlayedInGame(played) : l10n.playedInGame(played),
      ?_move.explanation(l10n),
      // After that, there is more to read about what the other side can do.
      if (_move.node.children.firstOrNull case final answer? when !_isDone)
        l10n.answeredInGame(answer.side.name, nameOf(answer)),
    ].join(' ');
  }

  /// The same answers as in the report, because this is where the user has the mistake in mind.
  List<MoveQuestion> _why(AppLocalizations l10n, String Function(MoveNode move) nameOf) =>
      ExplanationWords(l10n, _explanation, user: widget.moment.user, nameOf: nameOf).questions;

  late final _explanation = Explanation(_move);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final faint = theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
    final tried = _game.moves.lastOrNull;
    final (icon, color, text) = switch (_verdict) {
      _ when _isRevealed => (
        Icons.lightbulb,
        colors.primary,
        l10n.bestWas(tried!.numberedFigurine),
      ),
      _ when _isChecking => (Icons.hourglass_top, colors.onSurfaceVariant, l10n.checkingMove),
      Verdict.best => (Icons.star, colors.goodMove, l10n.bestMoveFound),
      Verdict.good => (Icons.check_circle, colors.goodMove, l10n.goodMoveFound),
      Verdict.wrong => (
        Icons.cancel,
        colors.blunder,
        tried?.move == _move.node.move ? l10n.sameMistake : l10n.notGoodEnough,
      ),
      null when _isHinted => (
        Icons.lightbulb,
        colors.primary,
        pieceHint(l10n, _move.positionBefore, _best.move),
      ),
      null => (null, null, l10n.findBetterMove(_move.node.side.name)),
    };
    // The best move is still worth knowing if another one was good enough.
    final best = _verdict == Verdict.good ? _best : null;

    return ExerciseLayout(
      title: widget.title ?? widget.moment.title,
      subtitle: widget.title == null ? null : widget.moment.title,
      progress: widget.progress,
      closeLabel: l10n.stopPractising,
      onClose: widget.onClose,
      game: _game,
      marks: marksOn(
        context,
        ref,
        _game,
        MarkPlace.retrying,
        threatsOf: {_move.node.side.opposite},
      ),
      orientation: _move.node.side,
      onMove: _isDone || _isChecking || !_game.isAtStart ? null : _attempt,
      mainButton: _isDone
          ? (label: widget.nextLabel, onPressed: widget.onNext)
          : _verdict == Verdict.wrong
          ? (label: l10n.retry, onPressed: _tryAgain)
          : null,
      helpButton: _isDone
          ? null
          : _isHinted
          ? HelpButton(l10n.showAnswer, onPressed: _reveal)
          : HelpButton(l10n.hint, icon: Icons.lightbulb_outline, onPressed: _hint),
      question: [
        ExerciseMessage(
          icon: icon,
          color: color,
          text: tried == null || _isRevealed ? text : '${tried.numberedFigurine}: $text',
          detail: best == null ? null : l10n.bestWas(best.numberedFigurine),
          semanticLabel: [
            text,
            ?tried?.inWords(l10n),
            if (best != null) l10n.bestWas(best.inWords(l10n)),
          ].join('. '),
        ),
        const SizedBox(height: 4),
        Text(
          _inGame(l10n, (move) => move.figurine, _move.node.numberedFigurine),
          semanticsLabel: _inGame(l10n, (move) => move.inWords(l10n), _move.node.inWords(l10n)),
          style: faint,
        ),
      ],
      details: [
        if (_isDone) ...[
          MoveAnswers(
            _why(l10n, (move) => move.figurine),
            spoken: _why(l10n, (move) => move.inWords(l10n)),
            isDense: true,
          ),
          ExerciseLink(l10n.openInReport, onPressed: _showInGame),
        ],
      ],
    );
  }
}
