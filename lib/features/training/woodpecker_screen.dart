import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/design/woodpecker_icon.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

/// The sets of puzzles that the user solves again and again.
class WoodpeckerScreen extends ConsumerWidget {
  const WoodpeckerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sets = ref.watch(woodpeckerProvider);
    void create() => context.go('$setsLocation/new');
    return TrainingPage(
      title: l10n.woodpecker,
      child: sets.isEmpty
          ? _Welcome(onCreate: create)
          : ListView(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 24),
              children: [
                InColumns(minWidth: 320, max: 2, children: [for (final set in sets) _Entry(set)]),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.icon(
                      onPressed: create,
                      icon: const Icon(Icons.add),
                      label: Text(l10n.newSet),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Says what this is, to somebody who has no set yet.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              const AccentIcon.drawn(WoodpeckerIcon(), accent: Accent.brick, size: 96),
              const SizedBox(height: 24),
              Text(l10n.noSetsYet, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(
                l10n.aboutWoodpecker,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add),
                label: Text(l10n.createSet),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Entry extends ConsumerWidget {
  const _Entry(this.set);

  final WoodpeckerSet set;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final isWaiting = set.isWaiting(today);
    return AsButton(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: AppTheme.cardRadius,
          onTap: () => context.go(setLocation(set.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                CycleRing(set),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(set.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        set.contents(l10n),
                        style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        set.status(l10n, today),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: isWaiting ? colors.primary : colors.onSurfaceVariant,
                          fontWeight: isWaiting ? FontWeight.w700 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How many cycles of a set are done, as a ring around the number.
class CycleRing extends StatelessWidget {
  const CycleRing(this.set, {super.key});

  final WoodpeckerSet set;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final done = set.finished.length;
    final cycles = set.plan.cycles;
    return Semantics(
      label: l10n.cyclesDoneOf(done, cycles),
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: ((done + (set.open == null ? 0 : set.open!.done / set.size)) / cycles).clamp(
                  0,
                  1,
                ),
                strokeWidth: 5,
                strokeCap: StrokeCap.round,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
            // The size of the ring does not change with the size of the text.
            MediaQuery.withNoTextScaling(
              child: Text('$done/$cycles', style: theme.textTheme.labelMedium),
            ),
          ],
        ),
      ),
    );
  }
}
