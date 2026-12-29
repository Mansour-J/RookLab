import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_progress.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Called with a download that the user was asked about and does not want now. Overridden in
/// `app/connections.dart`.
final onDownloadRefusedProvider = Provider<void Function(Download download)>((ref) => (_) {});

/// Asks the user whenever something in the app needs a download, wherever that is.
class DownloadPrompt extends ConsumerStatefulWidget {
  const DownloadPrompt({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DownloadPrompt> createState() => _DownloadPromptState();
}

class _DownloadPromptState extends ConsumerState<DownloadPrompt> {
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    ref
      ..listenManual(wantedDownloadsProvider, (before, wanted) {
        if (wanted.difference(before ?? const {}).isNotEmpty) _open(isNew: true);
      }, fireImmediately: true)
      // It may have failed while the user was doing something else.
      ..listenManual(downloadsProvider, (before, downloads) {
        final hasFailed = ref
            .read(wantedDownloadsProvider)
            .any((it) => before?[it] is Downloading && downloads[it] is NotDownloaded);
        if (hasFailed) _open(isNew: false);
      });
  }

  /// [isNew] tells whether the user has not been asked yet, and so has not seen it fail either.
  void _open({required bool isNew}) {
    if (_isOpen) return;
    _isOpen = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) async {
        if (mounted && ref.read(wantedDownloadsProvider).isNotEmpty) {
          if (isNew) {
            ref.read(downloadsProvider.notifier).forgetProblems(ref.read(wantedDownloadsProvider));
          }
          await showDialog<bool>(context: context, builder: (_) => const _DownloadDialog({}));
        }
        _isOpen = false;
        if (!mounted) return;
        // Whoever closes it without a download does not want one now.
        final downloads = ref.read(downloadsProvider);
        ref.read(wantedDownloadsProvider.notifier).refuse({
          for (final download in ref.read(wantedDownloadsProvider))
            if (downloads[download] is NotDownloaded) download,
        });
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Asks for [_asked], and for whatever else the app waits for. Returns true once everything is there.
class _DownloadDialog extends ConsumerStatefulWidget {
  const _DownloadDialog(this._asked);

  final Set<Download> _asked;

  @override
  ConsumerState<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends ConsumerState<_DownloadDialog> {
  /// Only grows, so that the dialog does not change while it disappears.
  late final _shown = {...widget._asked, ...ref.read(wantedDownloadsProvider)};
  bool _isClosing = false;

  void _close({required bool isReady}) {
    if (_isClosing) return;
    _isClosing = true;
    Navigator.pop(context, isReady);
  }

  /// However the dialog was closed. What failed was wanted, and so was what is still on its way.
  void _onClosed() {
    final downloads = ref.read(downloadsProvider);
    for (final download in _shown) {
      if (downloads[download] case NotDownloaded(problem: null)) {
        ref.read(onDownloadRefusedProvider)(download);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final downloads = ref.watch(downloadsProvider);
    final controller = ref.read(downloadsProvider.notifier);
    ref
      ..listen(wantedDownloadsProvider, (_, wanted) => setState(() => _shown.addAll(wanted)))
      ..listen(downloadsProvider, (_, downloads) {
        if (_shown.every((it) => downloads[it]!.isReady)) _close(isReady: true);
      });
    final shown = Download.values.where(_shown.contains).toList();
    final missing = shown.where((it) => downloads[it] is NotDownloaded).toList();
    final hasFailed = missing.any((it) => (downloads[it]! as NotDownloaded).problem != null);

    return PopScope(
      onPopInvokedWithResult: (_, _) => _onClosed(),
      child: AlertDialog(
        scrollable: true,
        title: Text(
          shown.length == 1 ? l10n.downloadTitle(shown.single.name) : l10n.downloadsTitle,
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.aboutDownloads),
              for (final download in shown) ...[
                const SizedBox(height: 16),
                if (shown.length > 1) Text(download.name, style: theme.textTheme.titleSmall),
                DownloadProgress(download),
              ],
            ],
          ),
        ),
        actions: missing.isEmpty
            ? [
                TextButton(
                  onPressed: () {
                    _close(isReady: false);
                    shown.forEach(controller.cancel);
                  },
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => _close(isReady: false),
                  child: Text(l10n.downloadInBackground),
                ),
              ]
            : [
                TextButton(onPressed: () => _close(isReady: false), child: Text(l10n.notNow)),
                FilledButton.icon(
                  onPressed: () => missing.forEach(controller.start),
                  icon: const Icon(Icons.download),
                  label: Text(hasFailed ? l10n.tryAgain : l10n.download),
                ),
              ],
      ),
    );
  }
}

/// Asks the user for those of [downloads] that are not there yet. Returns whether everything is there,
/// and not later: whoever lets it go on in the background does something else meanwhile.
Future<bool> askForDownloads(BuildContext context, WidgetRef ref, Set<Download> downloads) async {
  final missing = downloads.where((it) => !ref.read(isReadyProvider(it))).toSet();
  if (missing.isEmpty) return true;
  ref.read(downloadsProvider.notifier).forgetProblems(missing);
  final isReady = await showDialog<bool>(
    context: context,
    builder: (_) => _DownloadDialog(missing),
  );
  return isReady ?? false;
}
