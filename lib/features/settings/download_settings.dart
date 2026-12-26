import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download_progress.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// What can be downloaded, how far it is, and a way to have the room back.
class DownloadSettings extends ConsumerWidget {
  const DownloadSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final downloads = ref.watch(downloadsProvider);
    final controller = ref.read(downloadsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: download, value: status) in downloads.entries)
          if (status is! BuiltIn)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(download.name, style: theme.textTheme.bodyLarge),
                        DownloadProgress(download),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  switch (status) {
                    Downloading() => IconButton(
                      onPressed: () => controller.cancel(download),
                      tooltip: l10n.cancelDownload(download.name),
                      icon: const Icon(Icons.close),
                    ),
                    Downloaded() => IconButton(
                      onPressed: () => unawaited(controller.clear(download)),
                      tooltip: l10n.clearDownload(download.name),
                      icon: const Icon(Icons.delete_outline),
                    ),
                    NotDownloaded() || BuiltIn() => IconButton.filledTonal(
                      onPressed: () => controller.start(download),
                      tooltip: l10n.downloadTitle(download.name),
                      icon: const Icon(Icons.download),
                    ),
                  },
                ],
              ),
            ),
      ],
    );
  }
}
