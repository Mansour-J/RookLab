import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/training.dart';

/// Says how much there is to repeat today, and starts with it.
class TodayCard extends ConsumerWidget {
  const TodayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final due = ref.watch(dueProvider);
    final days = ref.watch(trainingProvider.select((it) => it.daysInARow));
    final kinds = [
      for (final (count, inWords) in [
        (due.whereType<DueMistake>().length, l10n.dueMistakes),
        (due.whereType<DueOpening>().length, l10n.dueOpenings),
        (due.whereType<DuePosition>().length, l10n.duePositions),
        (due.whereType<DueTrap>().length, l10n.dueTraps),
        (due.whereType<DuePuzzle>().length, l10n.puzzlesInSet),
      ])
        if (count > 0) inWords(count),
    ];
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.dueCount(due.length), style: theme.textTheme.titleLarge),
        if (kinds.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            kinds.join(', '),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );
    final button = due.isEmpty
        ? FilledButton.icon(
            onPressed: () => context.go('/training/puzzles'),
            icon: const Icon(Icons.extension_outlined),
            label: Text(l10n.solvePuzzles),
          )
        : FilledButton.icon(
            onPressed: () => context.go('/training/today'),
            icon: const Icon(Icons.play_arrow),
            label: Text(l10n.startTraining),
          );
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  columnsIn(context, constraints.maxWidth, minWidth: 260) > 1
                  ? Row(
                      children: [
                        Expanded(child: text),
                        const SizedBox(width: 16),
                        button,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [text, const SizedBox(height: 12), button],
                    ),
            ),
          ),
          const Divider(),
          AsButton(
            child: InkWell(
              onTap: () => context.go('/training/progress'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.show_chart, size: 20, color: Accent.plum.of(context)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(days == 0 ? l10n.progressTitle : l10n.daysInARowCount(days)),
                    ),
                    Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
