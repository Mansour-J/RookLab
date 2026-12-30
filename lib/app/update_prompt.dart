import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/features/settings/settings_part.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:rooklab/updates/updates.dart';

/// Looks for a new version when the app starts, and tells the user if there is one. Without the internet
/// nothing happens.
class UpdatePrompt extends ConsumerStatefulWidget {
  const UpdatePrompt({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends ConsumerState<UpdatePrompt> {
  /// Whether there is something to tell.
  bool _isWaiting = false;
  bool _isInFront = true;

  @override
  void initState() {
    super.initState();
    if (ref.read(looksForUpdatesProvider)) unawaited(_look());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another dialog comes first.
    _isInFront = ModalRoute.isCurrentOf(context) ?? true;
    _tell();
  }

  Future<void> _look() async {
    final status = await ref.read(updatesProvider.notifier).lookQuietly(appVersion);
    if (!mounted) return;
    _isWaiting = switch (status) {
      // A store may not have it yet, and whoever builds the app knows where to get it.
      UpdateByHand(:final reason) => reason != ByHand.store && reason != ByHand.development,
      UpdateFound() => true,
      _ => false,
    };
    _tell();
  }

  void _tell() {
    if (!_isWaiting || !_isInFront) return;
    _isWaiting = false;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => unawaited(_open()))
      ..ensureVisualUpdate();
  }

  Future<void> _open() async {
    if (!mounted) return;
    final status = ref.read(updatesProvider);
    // The user may have found it in the settings meanwhile.
    if (status is! UpdateAvailable && status is! UpdateByHand) return;
    final wantsIt = await showDialog<bool>(
      context: context,
      builder: (_) => _UpdateDialog('${(status as UpdateFound).release.version}'),
    );
    if (!mounted || wantsIt != true) return;
    ref.read(updateHintProvider.notifier).show();
    ref.read(routerProvider).go(SettingsPart.updates.location);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog(this.version);

  final String version;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.newVersionTitle),
      content: Text(l10n.newVersionText(version, appVersion)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.stayOnOldVersion),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.updateForFree),
        ),
      ],
    );
  }
}
