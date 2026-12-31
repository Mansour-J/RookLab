import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/training/new_set_page.dart';
import 'package:rooklab/features/training/spaced_plan.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/spaced_repetition.dart';

/// Asks what a new set of puzzles for spaced repetition is made of.
class NewSpacedSetScreen extends ConsumerStatefulWidget {
  const NewSpacedSetScreen({super.key});

  @override
  ConsumerState<NewSpacedSetScreen> createState() => _NewSpacedSetScreenState();
}

class _NewSpacedSetScreenState extends ConsumerState<NewSpacedSetScreen> {
  SpacedPlan _plan = const SpacedPlan();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return NewSetPage(
      names: {for (final set in ref.watch(spacedProvider)) set.name},
      sizeHint: l10n.spacedSizeHint,
      plan: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          SpacedPlanFields(_plan, onChanged: (plan) => setState(() => _plan = plan)),
          Text(
            l10n.moreOptionsLater,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
      onBack: () => context.go(spacedLocation),
      create: (set) => ref
          .read(spacedProvider.notifier)
          .create(
            name: set.name,
            source: set.source,
            choice: set.choice,
            count: set.count,
            plan: _plan,
            random: set.random,
          ),
      onCreated: (id) => context.go(spacedSetLocation(id)),
    );
  }
}
