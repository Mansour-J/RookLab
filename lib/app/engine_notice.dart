import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Tells the user when the engine has to do without something that they have chosen for it.
class EngineNotice extends ConsumerStatefulWidget {
  const EngineNotice({super.key, required this.location, required this.child});

  /// The page that is open.
  final String location;

  final Widget child;

  @override
  ConsumerState<EngineNotice> createState() => _EngineNoticeState();
}

class _EngineNoticeState extends ConsumerState<EngineNotice> {
  /// The latest message, as long as it is in sight.
  Object? _message;

  /// That page says it by itself.
  bool get _isSaid => widget.location == EngineOptions.path;

  @override
  void didUpdateWidget(EngineNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isSaid || widget.location == oldWidget.location || _message == null) return;
    // It would cover the buttons that help.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
  }

  void _tell(EngineTrouble trouble) {
    final l10n = AppLocalizations.of(context);
    final text = switch (trouble) {
      EngineTrouble.memory => l10n.memoryFailed(
        l10n.megabytes(ref.read(engineSizeProvider).ordinaryMemory),
      ),
      EngineTrouble.tablebases => l10n.tablebasesFailed,
      EngineTrouble.ownEngine => l10n.ownEngineFailed(
        ref.read(ownEngineProvider)?.name ?? l10n.ownEngine,
      ),
    };
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final message = _message = messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: l10n.destinationSettings,
          onPressed: () => context.go(EngineOptions.path),
        ),
        persist: false,
      ),
    );
    unawaited(
      message.closed.whenComplete(() {
        if (identical(_message, message)) _message = null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(engineTroublesProvider, (before, now) {
      if (_isSaid) return;
      now.difference(before ?? const {}).forEach(_tell);
    });
    return widget.child;
  }
}
