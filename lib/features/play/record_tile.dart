import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/bot_records.dart';
import 'package:rooklab/storage/bot_game_table.dart';

/// How the user has done against an [opponent]. Leads to the records against all of them.
class RecordTile extends ConsumerWidget {
  const RecordTile(this.opponent, {super.key});

  final Opponent opponent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final records = ref.watch(botRecordsProvider);
    // Before the first game there is nothing to say.
    if (records.isEmpty) return const SizedBox();
    final record = records[opponent.name];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(record == null ? l10n.noRecord : l10n.yourRecord(_inWords(l10n, record))),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => unawaited(showDialog(context: context, builder: (_) => const _Records())),
    );
  }
}

String _inWords(AppLocalizations l10n, BotRecord record) =>
    l10n.recordInWords(record.won, record.drawn, record.lost);

class _Records extends ConsumerWidget {
  const _Records();

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.resetRecordsQuestion),
        scrollable: true,
        content: Text(l10n.explainResetRecords),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.resetRecords),
          ),
        ],
      ),
    );
    if (isSure != true || !context.mounted) return;
    ref.read(botRecordsProvider.notifier).reset();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.yourRecords),
      scrollable: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      content: Column(
        children: [
          for (final MapEntry(key: name, value: record) in ref.watch(botRecordsProvider).entries)
            ListTile(title: Text(name), subtitle: Text(_inWords(l10n, record))),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => unawaited(_reset(context, ref)),
          child: Text(l10n.resetRecords),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
      ],
    );
  }
}
