import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_words.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// How far a download is, or why it failed. Without either, it is what the download is for.
class DownloadProgress extends ConsumerWidget {
  const DownloadProgress(this.download, {super.key});

  final Download download;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final size = ref.watch(downloadStoreProvider).sizeOf(download) ?? 0;
    switch (ref.watch(downloadsProvider)[download]!) {
      case Downloading(:final received):
        final isUnpacking = received >= size;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isUnpacking
                  ? l10n.downloadUnpacking
                  : l10n.downloadProgress(megabytes(received), megabytes(size)),
              style: faint,
            ),
            const SizedBox(height: 8),
            // The text says it too.
            ExcludeSemantics(
              child: LinearProgressIndicator(value: isUnpacking ? null : received / size),
            ),
          ],
        );
      case NotDownloaded(:final problem?):
        return Text(
          problem.inWords(l10n),
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
        );
      case Downloaded():
        return Text(
          '${l10n.downloadDone} · ${l10n.sizeInMegabytes(megabytes(size))}',
          style: faint,
        );
      case NotDownloaded() || BuiltIn():
        return Text(
          '${download.purpose(l10n)} · ${l10n.sizeInMegabytes(megabytes(size))}',
          style: faint,
        );
    }
  }
}
