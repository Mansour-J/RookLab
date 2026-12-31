import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/progress_ring.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';

/// The sets of puzzles of which each comes back when it is due.
class SpacedScreen extends ConsumerWidget {
  const SpacedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sets = ref.watch(spacedProvider);
    void create() => context.go('$spacedLocation/new');
    return TrainingPage(
      title: l10n.spaced,
      child: sets.isEmpty
          ? SetWelcome(
              icon: const AccentIcon(Icons.event_repeat, accent: Accent.green, size: 96),
              text: l10n.aboutSpaced,
              onCreate: create,
            )
          : SetList(onCreate: create, entries: [for (final set in sets) _Entry(set)]),
    );
  }
}

class _Entry extends ConsumerWidget {
  const _Entry(this.set);

  final SpacedSet set;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final (:text, :isWaiting) = set.status(l10n, today);
    final known = set.stages[SpacedStage.known]! + set.stages[SpacedStage.mastered]!;
    return SetEntry(
      ring: ProgressRing(
        value: known / set.size,
        text: l10n.percent((known / set.size * 100).floor()),
        label: l10n.knownShare(known, set.size),
      ),
      name: set.name,
      contents: set.contents(l10n),
      status: text,
      isWaiting: isWaiting,
      onTap: () => context.go(spacedSetLocation(set.id)),
    );
  }
}

/// Instead of a set that was deleted.
class SpacedSetGone extends StatelessWidget {
  const SpacedSetGone({super.key});

  @override
  Widget build(BuildContext context) =>
      SetGone(title: AppLocalizations.of(context).spaced, onBack: () => context.go(spacedLocation));
}
