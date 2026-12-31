import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/folding_line.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/spaced_plan.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/spaced_repetition.dart';

/// Lets the user change the name and the plan of a set, and what holds for all sets. Everything counts at once, as in
/// the settings. What matters most is in sight, and the rest is below a line.
class SpacedOptionsScreen extends ConsumerStatefulWidget {
  const SpacedOptionsScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<SpacedOptionsScreen> createState() => _SpacedOptionsScreenState();
}

class _SpacedOptionsScreenState extends ConsumerState<SpacedOptionsScreen> {
  bool _showsMore = false;

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(spacedSetProvider(id));
    if (set == null) return const SetGone();
    void change({String? name, SpacedPlan? plan}) {
      // As it is by now, and not as it was when this was built.
      final now = ref.read(spacedSetProvider(id)) ?? set;
      ref.read(spacedProvider.notifier).change(id, name: name ?? now.name, plan: plan ?? now.plan);
    }

    return TrainingPage(
      title: l10n.setOptions,
      width: PageWidth.choices,
      onBack: () => context.go(spacedSetLocation(set.id)),
      backLabel: l10n.backToSet,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SetNameField(set.name, onChanged: (name) => change(name: name)),
          const SizedBox(height: 24),
          SpacedPlanFields(set.plan, onChanged: (plan) => change(plan: plan)),
          const SizedBox(height: 16),
          Card(
            child: FoldingLine(
              label: Text(l10n.moreOptions),
              isOpen: _showsMore,
              onTap: () => setState(() => _showsMore = !_showsMore),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MoreSpacedPlanFields(set.plan, onChanged: (plan) => change(plan: plan)),
                  const Divider(height: 48),
                  SettingTitle(l10n.forAllSets),
                  for (final (provider, label) in [
                    (spacedGoesOnProvider, l10n.goOnByItself),
                    (spacedClockProvider, l10n.showSpacedClock),
                  ])
                    SwitchTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(label),
                      value: ref.watch(provider),
                      onChanged: (isOn) => unawaited(ref.read(provider.notifier).select(isOn)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
