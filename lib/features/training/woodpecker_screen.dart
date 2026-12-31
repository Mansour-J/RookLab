import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/progress_ring.dart';
import 'package:rooklab/design/woodpecker_icon.dart';
import 'package:rooklab/features/training/set_parts.dart';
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
          ? SetWelcome(
              icon: const AccentIcon.drawn(WoodpeckerIcon(), accent: Accent.brick, size: 96),
              text: l10n.aboutWoodpecker,
              onCreate: create,
            )
          : SetList(onCreate: create, entries: [for (final set in sets) _Entry(set)]),
    );
  }
}

class _Entry extends ConsumerWidget {
  const _Entry(this.set);

  final WoodpeckerSet set;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final done = set.finished.length;
    final cycles = set.plan.cycles;
    return SetEntry(
      ring: ProgressRing(
        value: (done + (set.open == null ? 0 : set.open!.done / set.size)) / cycles,
        text: '$done/$cycles',
        label: l10n.cyclesDoneOf(done, cycles),
      ),
      name: set.name,
      contents: set.contents(l10n),
      status: set.status(l10n, today),
      isWaiting: set.isWaiting(today),
      onTap: () => context.go(setLocation(set.id)),
    );
  }
}
