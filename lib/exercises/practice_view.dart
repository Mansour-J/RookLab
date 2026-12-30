import 'package:dartchess/dartchess.dart' show Move;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/library/move_judge.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/marks/marks_on_board.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/signals/signals.dart';

/// A mistake for which the user looks for something better.
typedef PracticeMoment = ({
  ReviewedMove move,

  /// When the engine stopped thinking about a position in the analysis that calls this a mistake.
  EngineLimit limit,

  /// The game it is from.
  String title,
});

/// Puts the user back to where they went wrong, one mistake after the other.
class PracticeView extends StatefulWidget {
  const PracticeView({super.key, required this.moments, this.onFinished, required this.onClose});

  final List<PracticeMoment> moments;

  /// Called once for each of the [moments], with whether the first attempt was a good one.
  final void Function(int index, {required bool isSolved})? onFinished;

  final VoidCallback onClose;

  @override
  State<PracticeView> createState() => _PracticeViewState();
}

class _PracticeViewState extends State<PracticeView> {
  int _index = 0;

  /// For how many the user found a good move without help, however many attempts it took.
  int _found = 0;

  void _finish({required bool isFound, required bool isSolved}) {
    setState(() => _found += isFound ? 1 : 0);
    widget.onFinished?.call(_index, isSolved: isSolved);
  }

  @override
  Widget build(BuildContext context) {
    final PracticeView(:moments, :onClose) = widget;
    final isLast = _index == moments.length - 1;
    return _Practice(
      key: ValueKey(_index),
      moment: moments[_index],
      number: _index + 1,
      count: moments.length,
      found: _found,
      onFinished: _finish,
      onNext: isLast ? onClose : () => setState(() => _index++),
      onClose: onClose,
    );
  }
}

class _Practice extends ConsumerStatefulWidget {
  const _Practice({
    super.key,
    required this.moment,
    required this.number,
    required this.count,
    required this.found,
    required this.onFinished,
    required this.onNext,
    required this.onClose,
  });

  final PracticeMoment moment;
  final int number;
  final int count;
  final int found;
  final void Function({required bool isFound, required bool isSolved}) onFinished;
  final VoidCallback onNext;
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
      widget.onFinished(isFound: true, isSolved: !_hasFailed);
    }
  }

  void _tryAgain() => setState(() {
    _game = _game.toStart();
    _verdict = null;
  });

  void _reveal() {
    setState(() {
      _game = Game(_move.positionBefore).play(_move.before.line.first);
      _verdict = null;
      _isChecking = false;
      _isRevealed = true;
    });
    widget.onFinished(isFound: false, isSolved: false);
  }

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
      null => (Icons.search, colors.primary, l10n.findBetterMove(_move.node.side.name)),
    };
    // The best move is still worth knowing if another one was good enough.
    final best = _verdict == Verdict.good ? _best : null;

    return ExerciseLayout(
      title: widget.moment.title,
      subtitle: l10n.mistakeNumber(widget.number, widget.count),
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
      buttons: _isDone
          ? [
              FilledButton(
                onPressed: widget.onNext,
                child: Text(widget.number == widget.count ? l10n.finish : l10n.nextOne),
              ),
            ]
          : [
              TextButton(onPressed: _reveal, child: Text(l10n.showAnswer)),
              if (_verdict == Verdict.wrong)
                FilledButton(onPressed: _tryAgain, child: Text(l10n.retry)),
            ],
      children: [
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
        const SizedBox(height: 12),
        Text(
          l10n.playedInGame(_move.node.numberedFigurine, _move.explanation(l10n) ?? '').trim(),
          semanticsLabel: l10n
              .playedInGame(_move.node.inWords(l10n), _move.explanation(l10n) ?? '')
              .trim(),
          style: faint,
        ),
        if (_isDone && widget.number == widget.count) ...[
          const SizedBox(height: 12),
          Text(l10n.solvedCount(widget.found, widget.count)),
        ],
      ],
    );
  }
}
