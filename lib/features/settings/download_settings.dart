import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_tile.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/exercises/puzzle_collections.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// What can be downloaded, how far it is, and a way to have the room back.
class DownloadSettings extends ConsumerWidget {
  const DownloadSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final downloads = ref.watch(downloadsProvider);
    final players = [
      for (final download in Download.of(DownloadGroup.players))
        if (downloads[download] is! BuiltIn) download,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (players.isNotEmpty) ...[
          _Group(l10n.downloadGroupPlayers),
          for (final download in players) DownloadTile(download),
          const SizedBox(height: 16),
        ],
        if (Download.of(DownloadGroup.puzzles).any((it) => downloads[it] is! BuiltIn)) ...[
          _Group(l10n.downloadGroupPuzzles),
          Text(
            l10n.aboutCollections,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          const PuzzleCollections(),
        ],
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title);

  final String title;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium));
}
