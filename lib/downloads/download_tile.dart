import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_progress.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Something that can be downloaded, how far it is, and what can be done about it.
class DownloadTile extends StatelessWidget {
  const DownloadTile(this.download, {super.key});

  final Download download;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(download.name, style: Theme.of(context).textTheme.bodyLarge),
              DownloadProgress(download),
            ],
          ),
        ),
        const SizedBox(width: 16),
        DownloadButton(download),
      ],
    ),
  );
}

/// Starts a download, stops it, or gives the room back. With a newer version there are two buttons.
class DownloadButton extends ConsumerWidget {
  const DownloadButton(this.download, {super.key, this.onStart});

  final Download download;

  /// Called when the user starts it.
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(downloadsProvider.notifier);
    void start() {
      controller.start(download);
      onStart?.call();
    }

    return switch (ref.watch(downloadsProvider)[download]!) {
      Downloading() => IconButton(
        onPressed: () => controller.cancel(download),
        tooltip: l10n.cancelDownload(download.name),
        icon: const Icon(Icons.close),
      ),
      Downloaded(:final isOlder) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isOlder)
            IconButton.filledTonal(
              onPressed: start,
              tooltip: l10n.updateDownload(download.name),
              icon: const Icon(Icons.update),
            ),
          IconButton(
            onPressed: () => unawaited(controller.clear(download)),
            tooltip: l10n.clearDownload(download.name),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      NotDownloaded() || BuiltIn() => IconButton.filledTonal(
        onPressed: start,
        tooltip: l10n.downloadTitle(download.name),
        icon: const Icon(Icons.download),
      ),
    };
  }
}
