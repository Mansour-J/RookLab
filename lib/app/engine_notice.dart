import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Tells the user when the engine has to do without something that they have chosen for it.
class EngineNotice extends ConsumerWidget {
  const EngineNotice({super.key, required this.location, required this.child});

  /// The page that is open.
  final String location;

  final Widget child;

  void _tell(BuildContext context, WidgetRef ref, EngineTrouble trouble) {
    final l10n = AppLocalizations.of(context);
    final text = switch (trouble) {
      EngineTrouble.memory => l10n.memoryFailed(
        l10n.megabytes(ref.read(engineSizeProvider).ordinaryMemory),
      ),
      EngineTrouble.tablebases => l10n.tablebasesFailed,
      EngineTrouble.ownEngine => l10n.ownEngineFailed(ref.read(ownEngineProvider)!.name),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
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
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(engineTroublesProvider, (before, now) {
      // That page says it by itself.
      if (location == EngineOptions.path) return;
      for (final trouble in now.difference(before ?? const {})) {
        _tell(context, ref, trouble);
      }
    });
    return child;
  }
}
