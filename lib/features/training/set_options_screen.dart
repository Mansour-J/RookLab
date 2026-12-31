import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/woodpecker_plan.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/woodpecker.dart';

/// Lets the user change the name and the plan of a set, and what holds for all sets. Everything counts at once, as in
/// the settings.
class SetOptionsScreen extends ConsumerStatefulWidget {
  const SetOptionsScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<SetOptionsScreen> createState() => _SetOptionsScreenState();
}

class _SetOptionsScreenState extends ConsumerState<SetOptionsScreen> {
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: ref.read(woodpeckerSetProvider(widget.id))?.name);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _change({String? name, WoodpeckerPlan? plan}) {
    final set = ref.read(woodpeckerSetProvider(widget.id));
    if (set == null) return;
    ref
        .read(woodpeckerProvider.notifier)
        .change(set.id, name: name ?? set.name, plan: plan ?? set.plan);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(woodpeckerSetProvider(widget.id));
    if (set == null) return const SetGone();
    return TrainingPage(
      title: l10n.setOptions,
      width: PageWidth.choices,
      onBack: () => context.go(setLocation(set.id)),
      backLabel: l10n.backToSet,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: l10n.setName),
            onChanged: (name) {
              // Without one, it keeps what it had.
              if (name.trim().isNotEmpty) _change(name: name.trim());
            },
          ),
          const SizedBox(height: 24),
          PlanFields(set.plan, onChanged: (plan) => _change(plan: plan)),
          const Divider(height: 48),
          SettingTitle(l10n.forAllSets),
          for (final (provider, label) in [
            (woodpeckerGoesOnProvider, l10n.goOnByItself),
            (woodpeckerClockProvider, l10n.showWoodpeckerClock),
          ])
            SwitchTile(
              contentPadding: EdgeInsets.zero,
              title: Text(label),
              value: ref.watch(provider),
              onChanged: (isOn) => unawaited(ref.read(provider.notifier).select(isOn)),
            ),
        ],
      ),
    );
  }
}

/// Instead of a set that was deleted.
class SetGone extends StatelessWidget {
  const SetGone({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TrainingPage(
      title: l10n.woodpecker,
      onBack: () => context.go(setsLocation),
      backLabel: l10n.backToSets,
      child: TrainingMessage(l10n.setGone, icon: Icons.error_outline),
    );
  }
}
