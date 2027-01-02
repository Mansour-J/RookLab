import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/features/settings/update_section.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:rooklab/updates/updates.dart';

/// Looks for a new version when the app starts. If there is one, the app cannot be used before it is installed.
/// Without the internet nobody knows, and the app works as it is.
class UpdatePrompt extends ConsumerStatefulWidget {
  const UpdatePrompt({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends ConsumerState<UpdatePrompt> {
  bool _isOpen = false;
  bool _isInFront = true;

  bool get _isNeeded => _isInFront && ref.read(updatesProvider).isRequired;

  @override
  void initState() {
    super.initState();
    ref.listenManual(updatesProvider, (_, _) => _tell());
    if (ref.read(looksForUpdatesProvider)) {
      unawaited(ref.read(updatesProvider.notifier).lookQuietly(appVersion));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another dialog comes first.
    _isInFront = ModalRoute.isCurrentOf(context) ?? true;
    _tell();
  }

  void _tell() {
    if (!_isOpen && _isNeeded) unawaited(_open());
  }

  Future<void> _open() async {
    _isOpen = true;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (_isNeeded) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const _UpdateDialog(),
      );
    }
    if (!mounted) return;
    _isOpen = false;
    // The user cannot close it, but a page below may close whatever is in front of it. Then it comes back.
    _tell();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Stays until the new version has taken the place of this one.
class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog();

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    // Of its own, or the messages would be behind it.
    child: ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: AlertDialog(
          scrollable: true,
          title: Text(AppLocalizations.of(context).updateRequired),
          content: const SizedBox(width: 400, child: UpdateSteps()),
        ),
      ),
    ),
  );
}
