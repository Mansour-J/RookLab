import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/exercises/explanation_words.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/features/play/coach.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/help_switches.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_message.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/insights/explanation.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';

/// All that is said during a game: how it stands, what the last moves do, or why it waits.
class PlayMessages extends ConsumerWidget {
  const PlayMessages({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playProvider);
    if (state?.pauseStep case final step?) return _PauseMessage(step);
    final help = state == null ? Help.none : ref.watch(helpProvider).within(state.setup);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PlayMessage(),
        if (state != null && _isOnlyPlaying(state)) ...[
          // Below the message about that move, unless there is another one.
          if (help.explains &&
              state.review != null &&
              state.plannedMove == null &&
              state.draw == null)
            _Explanation(state.review!, state.setup),
          if (state.line.moves.lastOrNull case final move?
              when state.setup.playerOf(move.side) is Opponent)
            _OpponentRemark(state, help),
        ],
      ],
    );
  }

  /// Whether there is nothing that matters more, such as a hint or the end of the game.
  static bool _isOnlyPlaying(PlayState state) =>
      state.end == null && !state.hasFailed && state.game.isAtEnd && state.hintStep == null;
}

/// Why the game waits, or what would have been better.
class _PauseMessage extends ConsumerWidget {
  const _PauseMessage(this.step);

  final PauseStep step;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final PlayState(:review, :setup) = ref.watch(playProvider)!;
    final explanation = Explanation(review!);
    String say(String Function(MoveNode move) nameOf) {
      final words = ExplanationWords(l10n, explanation, user: setup.side, nameOf: nameOf);
      return step == PauseStep.answer ? words.inShort : words.better ?? '';
    }

    final (icon, color, text, spoken) = switch (step) {
      PauseStep.answer => (
        review.icon,
        review.color(colors),
        review.headline(l10n),
        review.spokenHeadline(l10n),
      ),
      PauseStep.best => (Icons.lightbulb, colors.primary, l10n.whatWasBetter, l10n.whatWasBetter),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: ExerciseMessage(
            icon: icon,
            color: color,
            text: text,
            detail: say((move) => move.figurine),
            semanticLabel: '$spoken. ${say((move) => move.inWords(l10n))} ${l10n.gamePaused}',
          ),
        ),
        HelpSwitch(
          review.costsMuch ? pauseAtBlundersProvider : pauseAtMistakesProvider,
          title: review.costsMuch ? l10n.pauseAtBlunders : l10n.pauseAtMistakes,
          isBelowMessage: true,
        ),
      ],
    );
  }
}

/// What the last move of the user does, or what is wrong with it.
class _Explanation extends StatelessWidget {
  const _Explanation(this.move, this.setup);

  final ReviewedMove move;
  final GameSetup setup;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String say(String Function(MoveNode move) nameOf) => move.judgement == null
        ? MoveIdeas.of(move.positionBefore, move.node.move).inWords(l10n).join(' ')
        : ExplanationWords(l10n, Explanation(move), user: setup.side, nameOf: nameOf).inShort;
    final text = say((move) => move.figurine);
    if (text.isEmpty) return const SizedBox();
    return Padding(
      // Below the text of the message, which has an icon in front of it.
      padding: const EdgeInsets.fromLTRB(50, 0, 16, 6),
      child: Semantics(
        container: true,
        liveRegion: true,
        label: say((move) => move.inWords(l10n)),
        excludeSemantics: true,
        child: Text(text),
      ),
    );
  }
}

/// How good the last move of the opponent is, and what it does. How to answer it is up to the user.
class _OpponentRemark extends StatelessWidget {
  const _OpponentRemark(this.state, this.help);

  final PlayState state;
  final Help help;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final PlayState(:line, :coach) = state;
    final move = line.moves.last;
    final review = help.judgesOpponent ? coach.review(line) : null;
    final ideas = help.explains
        ? MoveIdeas.of(line.back().position, move.move).inWords(l10n).join(' ')
        : '';
    if (review == null && ideas.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: ExerciseMessage(
        icon: review?.icon ?? Icons.info,
        color: review?.color(colors) ?? colors.primary,
        text: review?.headline(l10n) ?? move.numberedFigurine,
        detail: ideas.isEmpty ? null : ideas,
        semanticLabel: '${review?.spokenHeadline(l10n) ?? move.inWords(l10n)}. $ideas',
      ),
    );
  }
}
