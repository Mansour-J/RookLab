import 'dart:async';

import 'package:dartchess/dartchess.dart' show Move;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/training/exercise.dart';

/// Lets the user find the moves of a line, and answers for the other side.
///
/// Give it another key for another exercise.
class ExerciseView extends ConsumerStatefulWidget {
  const ExerciseView({
    super.key,
    required this.exercise,
    required this.title,
    this.subtitle,
    this.action,
    required this.question,
    this.seenText,
    this.helpedText,
    this.isGuided = false,
    this.detailsOf,
    this.onChanged,
    required this.onFinished,
    required this.nextLabel,
    required this.onNext,
    this.closeLabel,
    required this.onClose,
    this.keys = const [],
  });

  /// As it is at the start.
  final Exercise exercise;

  final String title;
  final String? subtitle;
  final Widget? action;

  /// What the user has to do.
  final String question;

  /// What to say after a mistake, or after a hint, if the exercise does not come back.
  final String? seenText;

  /// What to say after a hint, if it is something else than that the exercise comes back tomorrow, or does not.
  final String? helpedText;

  /// Whether the moves are shown, for somebody who does not know them yet. This is no test, so
  /// [onFinished] is not called.
  final bool isGuided;

  /// What there is to say besides, which can depend on how far the user is.
  final List<Widget> Function(Exercise exercise)? detailsOf;

  /// Called with how it stands: after every move of either side, right or wrong, and after a hint.
  final ValueChanged<Exercise>? onChanged;

  /// Called once, with how it went.
  final ValueChanged<ExerciseOutcome> onFinished;

  final String nextLabel;
  final VoidCallback onNext;

  /// If closing does not stop the training.
  final String? closeLabel;
  final VoidCallback onClose;

  /// What else can be done with the keyboard.
  final List<PageKey> keys;

  @override
  ConsumerState<ExerciseView> createState() => _ExerciseViewState();
}

class _ExerciseViewState extends ConsumerState<ExerciseView> {
  late Exercise _exercise = widget.exercise;
  Timer? _answer;

  /// Long enough to see the own move arrive before the other side answers.
  static const _pause = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    _answerSoon();
  }

  @override
  void dispose() {
    _answer?.cancel();
    super.dispose();
  }

  void _answerSoon() {
    if (_exercise.isAnswerDue) _answer = Timer(_pause, () => _continue(_exercise.answer()));
  }

  void _hint() {
    setState(() => _exercise = _exercise.hint());
    widget.onChanged?.call(_exercise);
  }

  void _continue(Exercise exercise) {
    final wasWrong = _exercise.wrong != null;
    setState(() => _exercise = exercise);
    final signals = ref.read(signalsProvider);
    if (exercise.wrong != null && !wasWrong) signals.give(Signal.wrong);
    if (exercise.isDone && !exercise.hasFailed && !widget.isGuided) signals.give(Signal.solved);
    widget.onChanged?.call(exercise);
    if (exercise.isDone) {
      if (!widget.isGuided) widget.onFinished(exercise.outcome);
    } else {
      _answerSoon();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final Exercise(:shown, :wrong, :isDone, :hasFailed, :hasHelp, :isHinted, :side) = _exercise;
    final canAsk = wrong != null || _exercise.isUsersTurn;
    final last = shown.moves.lastOrNull;
    final hasMoved = _exercise.game.moves.any((move) => move.side == side);
    final (icon, color, text) = switch (null) {
      _ when wrong != null => (Icons.cancel, colors.blunder, l10n.notTheMove),
      _ when isDone && widget.isGuided => (Icons.school, colors.primary, l10n.guidedDone),
      _ when isDone && hasFailed => (
        Icons.flag,
        colors.primary,
        widget.seenText ?? l10n.exerciseSeen,
      ),
      _ when isDone && hasHelp => (
        Icons.check_circle,
        colors.goodMove,
        widget.helpedText ??
            (widget.seenText == null ? l10n.solvedWithHint : l10n.solvedWithHintOnce),
      ),
      _ when isDone => (Icons.star, colors.goodMove, l10n.exerciseSolved),
      _ when widget.isGuided => (Icons.arrow_outward, colors.primary, l10n.playAlong),
      _ when isHinted => (
        Icons.lightbulb,
        colors.primary,
        pieceHint(l10n, _exercise.game.position, _exercise.solution.move),
      ),
      _ when hasMoved => (Icons.check_circle, colors.goodMove, l10n.goOn),
      _ => (Icons.search, colors.primary, widget.question),
    };

    return ExerciseLayout(
      title: widget.title,
      subtitle: widget.subtitle,
      action: widget.action,
      closeLabel: widget.closeLabel ?? l10n.stopTraining,
      onClose: widget.onClose,
      game: shown,
      arrow: widget.isGuided && _exercise.isUsersTurn ? _exercise.solution.onBoard : null,
      orientation: side,
      onMove: _exercise.isUsersTurn ? (Move move) => _continue(_exercise.attempt(move)) : null,
      keys: widget.keys,
      mainButton: isDone
          ? (label: widget.nextLabel, onPressed: widget.onNext)
          : wrong != null
          ? (label: l10n.retry, onPressed: () => _continue(_exercise.takeBack()))
          : null,
      buttons: [
        if (isDone)
          TextButton(
            onPressed: () => ref.read(openOnBoardProvider)(_exercise.game, side),
            child: Text(l10n.openOnBoard),
          )
        // Whoever learns a line sees the move already.
        else if (isHinted || widget.isGuided)
          TextButton(
            onPressed: canAsk ? () => _continue(_exercise.reveal()) : null,
            child: Text(l10n.showMove),
          )
        else
          TextButton(onPressed: canAsk ? _hint : null, child: Text(l10n.hint)),
      ],
      children: [
        ExerciseMessage(
          icon: icon,
          color: color,
          text: wrong == null ? text : '${last!.numberedFigurine}: $text',
          semanticLabel: [text, ?last?.inWords(l10n)].join('. '),
        ),
        ...?widget.detailsOf?.call(_exercise),
        if (hasMoved || isDone) ...[const SizedBox(height: 12), _Moves(_exercise.game)],
      ],
    );
  }
}

/// The moves so far, in one paragraph.
class _Moves extends StatelessWidget {
  const _Moves(this.game);

  final Game game;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Text(
      [
        for (final (index, move) in game.moves.indexed)
          // Black's moves only need a number at the start.
          index == 0 || move.number != game.moves[index - 1].number
              ? move.numberedFigurine
              : move.figurine,
      ].join(' '),
      semanticsLabel: game.moves.map((move) => move.inWords(l10n)).join(', '),
      style: Theme.of(context).textTheme.bodyLarge,
    );
  }
}
