import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/share_bar.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/features/training/trap_exercise.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/due.dart';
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
    final known = {
      for (final review in state.reviews(TrainingKind.trap))
        if (review.level > 0) review.item,
    };
    final due = {for (final it in ref.watch(dueProvider).whereType<DueTrap>()) it.trap};
    return TrainingPage(
      title: l10n.trapsTitle,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(l10n.trapsKnown(known.length, Trap.values.length)),
                ShareBar([
                  (count: known.length, color: theme.colorScheme.goodMove),
                  (
                    count: Trap.values.length - known.length,
                    color: theme.colorScheme.surfaceContainerHighest,
                  ),
                ]),
              ],
            ),
          ),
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
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trap.summary(l10n)),
                      if (due.contains(trap))
                        Text(
                          l10n.dueNow,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  trailing: known.contains(trap.name)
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

class TrapScreen extends StatelessWidget {
  const TrapScreen(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final trap = Trap.values.where((trap) => trap.name == name).firstOrNull;
    if (trap == null) return const TrapsScreen();
    final next = Trap.values.skip(trap.index + 1).firstOrNull;
    void close() => context.go('/training/traps');
    return TrapExercise(
      key: ValueKey(trap),
      trap: trap,
      subtitle: l10n.trapsTitle,
      nextLabel: next == null ? l10n.finish : l10n.nextTrap,
      onNext: next == null ? close : () => context.go('/training/traps/${next.name}'),
      onClose: close,
    );
  }
}
