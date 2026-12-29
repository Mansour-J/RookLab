import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

/// All opening traps, by the side that sets them.
class TrapsScreen extends ConsumerWidget {
  const TrapsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(trainingProvider);
    final reviews = {for (final review in state.reviews(TrainingKind.trap)) review.item: review};
    final due = {for (final review in state.due(TrainingKind.trap)) review.item};
    return TrainingPage(
      title: l10n.trapsTitle,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          for (final side in const [Side.white, Side.black]) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                side == Side.white ? l10n.learningAsWhite : l10n.learningAsBlack,
                style: theme.textTheme.titleSmall,
              ),
            ),
            for (final trap in Trap.values)
              if (trap.side == side)
                ListTile(
                  title: Text(trap.title),
                  subtitle: due.contains(trap.name) ? Text(l10n.dueNow) : null,
                  trailing: (reviews[trap.name]?.level ?? 0) > 0
                      ? Icon(
                          Icons.check_circle,
                          color: theme.colorScheme.goodMove,
                          semanticLabel: l10n.lineKnown,
                        )
                      : null,
                  onTap: () => context.go('/training/traps/${trap.name}'),
                ),
          ],
        ],
      ),
    );
  }
}

class TrapScreen extends ConsumerStatefulWidget {
  const TrapScreen(this.name, {super.key});

  final String name;

  @override
  ConsumerState<TrapScreen> createState() => _TrapScreenState();
}

class _TrapScreenState extends ConsumerState<TrapScreen> {
  /// Nobody can set a trap that they have never seen.
  late bool _isGuided = _isNew;

  bool get _isNew =>
      ref.read(trainingProvider).reviews(TrainingKind.trap).every((it) => it.item != widget.name);

  @override
  void didUpdateWidget(TrapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name) _isGuided = _isNew;
  }

  void _close() => context.go('/training/traps');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final trap = Trap.values.where((trap) => trap.name == widget.name).firstOrNull;
    if (trap == null) return const TrapsScreen();
    final next = Trap.values.skip(trap.index + 1).firstOrNull;
    return ExerciseView(
      key: ValueKey((trap, _isGuided)),
      isGuided: _isGuided,
      exercise: trap.start(),
      title: trap.title,
      subtitle: l10n.trapsTitle,
      question: l10n.setTrap,
      detailsOf: (exercise) => [
        // Right after the move that loses, as long as nothing else was played.
        if (exercise.game.moves.length == trap.mistake && exercise.wrong == null) ...[
          const SizedBox(height: 12),
          Text(l10n.trapWhereWrong),
        ],
        if (exercise.isDone) ...[const SizedBox(height: 12), Text(trap.idea(l10n))],
      ],
      onFinished: ({required isSolved}) {
        ref.read(trainingProvider.notifier).finishTrap(trap, isSolved: isSolved);
        ref.read(countProvider)(Event.exerciseFinish(TrainingKind.trap, isSolved: isSolved));
      },
      nextLabel: _isGuided
          ? l10n.nowAlone
          : next == null
          ? l10n.finish
          : l10n.nextTrap,
      onNext: _isGuided
          ? () => setState(() => _isGuided = false)
          : next == null
          ? _close
          : () => context.go('/training/traps/${next.name}'),
      onClose: _close,
    );
  }
}
