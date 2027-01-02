import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// Saves everything in a file, and takes it over from one.
class BackupSection extends ConsumerWidget {
  const BackupSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // Without the games it would be no backup, and what is restored would be gone the next time.
    final isAvailable = !ref.watch(isDatabaseTemporaryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.aboutBackup,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            const SaveBackupButton(),
            OutlinedButton.icon(
              onPressed: isAvailable ? () => unawaited(_restore(context, ref)) : null,
              icon: const Icon(Icons.settings_backup_restore),
              label: Text(l10n.restoreBackup),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) => _try(context, (l10n) async {
    final bytes = await ref.read(openFileProvider)();
    if (bytes == null) return null;
    return l10n.backupRestored(await ref.read(backupProvider).restore(bytes));
  }, failure: (l10n) => l10n.restoreFailed);
}

/// Saves everything in a file.
class SaveBackupButton extends ConsumerWidget {
  const SaveBackupButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton.icon(
    onPressed: ref.watch(isDatabaseTemporaryProvider) ? null : () => unawaited(_save(context, ref)),
    icon: const Icon(Icons.save_alt),
    label: Text(AppLocalizations.of(context).saveBackup),
  );

  Future<void> _save(BuildContext context, WidgetRef ref) => _try(context, (l10n) async {
    final date = clock.now().toIso8601String().substring(0, 10);
    final bytes = ref.read(backupProvider).make();
    final isSaved = await ref.read(saveFileProvider)('RookLab $date.rooklab', bytes);
    return isSaved ? l10n.backupSaved : null;
  }, failure: (l10n) => l10n.saveFailed);
}

/// Tells what came of [action].
Future<void> _try(
  BuildContext context,
  Future<String?> Function(AppLocalizations l10n) action, {
  required String Function(AppLocalizations l10n) failure,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  String? message;
  try {
    message = await action(l10n);
  } on NotABackup {
    message = l10n.notABackup;
  } on NewerBackup {
    message = l10n.newerBackup;
  } on Object catch (error, stackTrace) {
    reportStorageError(error, stackTrace, 'while saving or restoring a backup');
    message = failure(l10n);
  }
  if (message == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
