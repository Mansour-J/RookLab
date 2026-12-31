import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/woodpecker_plan.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/woodpecker.dart';

/// Lets the user change the name and the plan of a set, and what holds for all sets. Everything counts at once, as in
/// the settings.
class SetOptionsScreen extends ConsumerWidget {
  const SetOptionsScreen(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(woodpeckerSetProvider(id));
    if (set == null) return const WoodpeckerSetGone();
    void change({String? name, WoodpeckerPlan? plan}) {
      // As it is by now, and not as it was when this was built.
      final now = ref.read(woodpeckerSetProvider(id)) ?? set;
      ref
          .read(woodpeckerProvider.notifier)
          .change(id, name: name ?? now.name, plan: plan ?? now.plan);
    }

    return TrainingPage(
      title: l10n.setOptions,
      width: PageWidth.choices,
      onBack: () => context.go(setLocation(set.id)),
      backLabel: l10n.backToSet,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SetNameField(set.name, onChanged: (name) => change(name: name)),
          const SizedBox(height: 24),
          PlanFields(set.plan, onChanged: (plan) => change(plan: plan)),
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
class WoodpeckerSetGone extends StatelessWidget {
  const WoodpeckerSetGone({super.key});

  @override
  Widget build(BuildContext context) => SetGone(
    title: AppLocalizations.of(context).woodpecker,
    onBack: () => context.go(setsLocation),
  );
}
