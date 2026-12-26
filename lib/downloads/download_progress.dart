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
    final store = ref.watch(downloadStoreProvider);
    final size = store.sizeOf(download) ?? 0;
    // Only a collection of puzzles says who made it and how large it gets.
    final about = switch (download.puzzles) {
      null => null,
      final count => l10n.collectionSource(count),
    };
    final installed = store.unpackedSizeOf(download);

    Widget error(String text) =>
        Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error));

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
        return error(problem.inWords(l10n));
      case Downloaded(:final isOlder, :final problem):
        if (problem != null) return error(problem.inWords(l10n));
        if (isOlder) return Text(l10n.collectionOutdated, style: faint);
        return Text(
          about == null
              ? '${l10n.downloadDone} · ${l10n.sizeInMegabytes(megabytes(size))}'
              : '$about\n${l10n.downloadDone} · ${l10n.collectionTakes(megabytes(installed ?? size))}',
          style: faint,
        );
      case NotDownloaded() || BuiltIn():
        return Text(
          about == null
              ? '${download.purpose(l10n)} · ${l10n.sizeInMegabytes(megabytes(size))}'
              : '${download.purpose(l10n)}. $about\n'
                    '${l10n.collectionSizes(megabytes(size), megabytes(installed ?? size))}',
          style: faint,
        );
    }
  }
}
