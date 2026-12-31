import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/progress_ring.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/set_words.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

/// How soon a set needs the user, the soonest first.
enum _Turn {
  /// Something is about to be forgotten.
  repeat,
  goOn,
  begin,

  /// It is better to do nothing with it today.
  wait,
  through;

  bool get isWaiting => index < wait.index;
}

/// What the list says about a set.
typedef _Entry = ({
  _Turn turn,
  Widget ring,
  String name,
  String about,
  String status,
  String button,
  String location,
});

/// All sets of puzzles, however they are trained. Those that wait for the user come first.
class PuzzleSetsScreen extends ConsumerWidget {
  const PuzzleSetsScreen({super.key});

  static _Entry _ofSpaced(SpacedSet set, AppLocalizations l10n, DateTime today) {
    return (
      turn: switch (null) {
        _ when !set.isBegun => _Turn.begin,
        _ when set.dueOn(today).isNotEmpty => _Turn.repeat,
        _ when set.newOn(today).isNotEmpty => _Turn.goOn,
        _ when set.ready.isNotEmpty || set.nextAfter(today) != null => _Turn.wait,
        _ => _Turn.through,
      },
      ring: ProgressRing(
        value: set.known / set.size,
        text: l10n.percent((set.known / set.size * 100).floor()),
        label: l10n.knownShare(set.known, set.size),
      ),
      name: set.name,
      about: l10n.setMethodAndSize(l10n.spaced, set.size),
      status: set.status(l10n, today),
      button: l10n.startTraining,
      location: spacedSetLocation(set.id),
    );
  }

  static _Entry _ofWoodpecker(WoodpeckerSet set, AppLocalizations l10n, DateTime today) {
    final done = set.finished.length;
    final cycles = set.plan.cycles;
    return (
      turn: switch (set.stageOn(today)) {
        SetStage.fresh => _Turn.begin,
        SetStage.open || SetStage.ready => _Turn.goOn,
        SetStage.resting => _Turn.wait,
        SetStage.through => _Turn.through,
      },
      ring: ProgressRing(
        value: (done + (set.open == null ? 0 : set.open!.done / set.size)) / cycles,
        text: '$done/$cycles',
        label: l10n.cyclesDoneOf(done, cycles),
      ),
      name: set.name,
      about: l10n.setMethodAndSize(l10n.woodpecker, set.size),
      status: set.status(l10n, today),
      button: set.open == null ? l10n.startTraining : l10n.goOnWithCycle,
      location: setLocation(set.id),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final all = [
      for (final set in ref.watch(spacedProvider)) _ofSpaced(set, l10n, today),
      for (final set in ref.watch(woodpeckerProvider)) _ofWoodpecker(set, l10n, today),
    ];
    final sorted = [for (final turn in _Turn.values) ...all.where((it) => it.turn == turn)];
    void create() => context.go(newSetLocation());
    return TrainingPage(
      title: l10n.puzzleSets,
      width: PageWidth.full,
      actions: [
        if (all.isNotEmpty)
          TextButton.icon(onPressed: create, icon: const Icon(Icons.add), label: Text(l10n.newSet)),
      ],
      child: all.isEmpty
          ? SetWelcome(onCreate: create)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                InColumns(
                  minWidth: setColumnWidth,
                  max: 2,
                  gap: 12,
                  children: [
                    for (final (index, entry) in sorted.indexed)
                      _SetCard(entry, isFirst: index == 0),
                  ],
                ),
              ],
            ),
    );
  }
}

class _SetCard extends StatelessWidget {
  const _SetCard(this.entry, {required this.isFirst});

  final _Entry entry;

  /// Only the button of one set stands out.
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (:turn, :ring, :name, :about, :status, :button, :location) = entry;
    void start() => context.go('$location/train');
    // Several buttons say the same, so a screen reader says of which set each is.
    final label = Text(button, semanticsLabel: '$button: $name');
    return Card(
      child: TaskRow(
        onTap: () => context.go(location),
        button: !turn.isWaiting
            ? null
            : isFirst
            ? FilledButton(onPressed: start, child: label)
            : FilledButton.tonal(onPressed: start, child: label),
        child: Row(
          children: [
            ring,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(name, style: theme.textTheme.titleMedium),
                  Text(
                    about,
                    style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  Text(
                    status,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: turn.isWaiting ? colors.primary : colors.onSurfaceVariant,
                      fontWeight: turn.isWaiting ? FontWeight.w700 : null,
                    ),
                  ),
                ],
              ),
            ),
            if (!turn.isWaiting) Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
