import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/training/runs.dart';

/// The part of the Training screen that leads to Puzzle Streak and Puzzle Storm.
class StreakAndStorm extends ConsumerWidget {
  const StreakAndStorm({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final runs = ref.watch(runsProvider);
    String record(RunKind kind) => switch (runs[kind]!) {
      (best: _, :final open?) => l10n.goOnAt(open),
      (:final best?, open: _) => l10n.yourBest(best),
      _ => l10n.noRunYet,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(l10n.streakAndStorm, style: Theme.of(context).textTheme.titleMedium),
          ),
          const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Tile(
                    icon: Icons.local_fire_department,
                    accent: Accent.brick,
                    title: l10n.streak,
                    text: l10n.streakIntro,
                    record: record(RunKind.streak),
                    path: '/training/streak',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Tile(
                    icon: Icons.bolt,
                    accent: Accent.amber,
                    title: l10n.storm,
                    text: l10n.stormIntro,
                    record: record(RunKind.storm),
                    path: '/training/storm',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.text,
    required this.record,
    required this.path,
  });

  final IconData icon;
  final Accent accent;
  final String title;
  final String text;
  final String record;
  final String path;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.colorScheme.onSurfaceVariant;
    return AsButton(
      child: Card(
        child: InkWell(
          onTap: () => context.go(path),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: accent.of(context)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: faint)),
                const SizedBox(height: 2),
                Text(record, style: theme.textTheme.labelLarge?.copyWith(color: faint)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
