import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app_destination.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/settings/open_or_copy.dart';
import 'package:rooklab/features/settings/statistics_section.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/statistics.dart';

/// Asks once whether RookLab may count what the user does.
///
/// That is only after they have got something out of it, and when they are done with something: they come back
/// to where they can choose what to do next, or put away a game.
class StatisticsPrompt extends ConsumerStatefulWidget {
  const StatisticsPrompt({super.key, required this.location, required this.child});

  /// The address of the page that is open.
  final String location;
  final Widget child;

  @override
  ConsumerState<StatisticsPrompt> createState() => _StatisticsPromptState();
}

class _StatisticsPromptState extends ConsumerState<StatisticsPrompt> {
  static final _choices = {
    for (final destination in [AppDestination.training, AppDestination.games, AppDestination.books])
      destination.path,
  };

  @override
  void didUpdateWidget(StatisticsPrompt oldWidget) {
    super.didUpdateWidget(oldWidget);
    final StatisticsPrompt(location: before) = oldWidget;
    final now = widget.location;
    final isBack = before.startsWith('$now/') || before.startsWith(boardLocation);
    if (_choices.contains(now) && now != before && isBack) _ask();
  }

  void _ask() {
    if (!_isTime) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => unawaited(_open()))
      ..ensureVisualUpdate();
  }

  bool get _isTime =>
      ref.read(statisticsProvider) is NotAsked && ref.read(statisticsProvider.notifier).wasOfUse;

  Future<void> _open() async {
    // Another question comes first. For this one there will be other times.
    if (!mounted || !_isTime || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    final agrees = await showDialog<bool>(
      context: context,
      // So that nobody answers it by accident.
      barrierDismissible: false,
      builder: (_) => const _StatisticsDialog(),
    );
    if (!mounted) return;
    final statistics = ref.read(statisticsProvider.notifier);
    // Whoever goes back instead of answering has not agreed.
    agrees ?? false ? statistics.allow(isInSettings: false) : statistics.refuse();
  }

  @override
  Widget build(BuildContext context) {
    // Not elsewhere, because this would load the game.
    if (widget.location == AppDestination.play.path) {
      ref.listen(playProvider, (before, now) {
        if (before?.end != null && now == null) _ask();
      });
    }
    return widget.child;
  }
}

class _StatisticsDialog extends ConsumerWidget {
  const _StatisticsDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.askForStatistics),
      content: SizedBox(
        width: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(l10n.whyStatistics),
            Text(l10n.whatIsCounted),
            Text(l10n.whereItIsCounted),
            Text(l10n.askYourParents),
            TextButton.icon(
              onPressed: () => openOrCopy(context, ref, statisticsPage),
              icon: const Icon(Icons.open_in_new),
              label: Text(l10n.everythingCounted),
            ),
          ],
        ),
      ),
      // With large text, one is above the other.
      actionsOverflowButtonSpacing: 8,
      actions: [
        // Both look the same, so that neither is the one to choose.
        FilledButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.refuseStatistics),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.allowStatistics),
        ),
      ],
    );
  }
}
