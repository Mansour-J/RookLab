import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/settings/feedback_dialog.dart';
import 'package:rooklab/features/settings/feedback_draft.dart';
import 'package:rooklab/features/settings/open_or_copy.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/statistics.dart';

/// Says everything that is counted, and what happens with it.
final statisticsPage = Uri.https(
  'rooklab.mansour.co.nz',
  '/privacy.html',
).replace(fragment: 'statistics');

/// Lets the user decide whether RookLab may count what they do.
class StatisticsSection extends ConsumerWidget {
  const StatisticsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final consent = ref.watch(statisticsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.countUse),
          subtitle: Text(l10n.explainStatistics),
          value: consent is Allowed,
          onChanged: (isOn) {
            final statistics = ref.read(statisticsProvider.notifier);
            isOn ? statistics.allow(isInSettings: true) : statistics.refuse();
          },
        ),
        if (consent case Allowed(:final id))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.deleteStatistics),
            subtitle: Text(l10n.explainDeleteStatistics(id)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _askToDelete(context, ref, l10n.pleaseDeleteStatistics(id)),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.everythingCounted),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => openOrCopy(context, ref, statisticsPage),
        ),
      ],
    );
  }

  /// Only the maker of RookLab can do that, so it is a message to them.
  void _askToDelete(BuildContext context, WidgetRef ref, String request) {
    final message = ref.read(feedbackProvider).message.trim();
    if (!message.contains(request)) {
      // Something may be there that was not sent yet.
      ref
          .read(feedbackProvider.notifier)
          .write(message: message.isEmpty ? request : '$message\n\n$request');
    }
    unawaited(showFeedbackDialog(context));
  }
}
