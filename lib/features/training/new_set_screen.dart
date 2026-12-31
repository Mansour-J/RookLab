import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/training/new_set_page.dart';
import 'package:rooklab/features/training/woodpecker_plan.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/woodpecker.dart';

/// Asks what a new set of puzzles for Woodpecker is made of.
class NewSetScreen extends ConsumerStatefulWidget {
  const NewSetScreen({super.key});

  @override
  ConsumerState<NewSetScreen> createState() => _NewSetScreenState();
}

class _NewSetScreenState extends ConsumerState<NewSetScreen> {
  WoodpeckerPlan _plan = usualPlan;

  @override
  Widget build(BuildContext context) => NewSetPage(
    names: {for (final set in ref.watch(woodpeckerProvider)) set.name},
    sizeHint: AppLocalizations.of(context).setSizeHint,
    plan: PlanFields(_plan, onChanged: (plan) => setState(() => _plan = plan)),
    onBack: () => context.go(setsLocation),
    create: (set) => ref
        .read(woodpeckerProvider.notifier)
        .create(
          name: set.name,
          source: set.source,
          choice: set.choice,
          count: set.count,
          plan: _plan,
          random: set.random,
        ),
    onCreated: (id) => context.go(setLocation(id)),
  );
}
