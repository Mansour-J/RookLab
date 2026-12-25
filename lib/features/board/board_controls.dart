import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/board/board_command.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Steps through the game, turns the board around, and turns the engine on.
class BoardControls extends StatelessWidget {
  const BoardControls({super.key});

  static const _icons = [
    BoardCommand.toStart,
    BoardCommand.back,
    BoardCommand.forward,
    BoardCommand.toEnd,
    BoardCommand.flip,
  ];

  /// The least width of a button with an icon.
  static const _iconWidth = 48.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth - _icons.length * _iconWidth;
        return Row(
          children: [
            for (final command in _icons) Expanded(child: BoardCommandButton(command)),
            if (_EngineSwitch.widthOf(context) <= room)
              const _EngineSwitch()
            else
              const Expanded(child: _EngineSwitch(hasLabel: false)),
          ],
        );
      },
    ),
  );
}

class _EngineSwitch extends ConsumerWidget {
  const _EngineSwitch({this.hasLabel = true});

  final bool hasLabel;

  static const _padding = EdgeInsets.symmetric(horizontal: 12);

  /// The width with a label.
  static double widthOf(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: AppLocalizations.of(context).engine,
        style: Theme.of(context).textTheme.labelLarge,
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    // The icon and the space beside it, and a little more.
    return width + _padding.horizontal + 18 + 8 + 2;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const command = BoardCommand.engine;
    final isOn = ref.watch(engineIsOnProvider);
    final colors = Theme.of(context).colorScheme;
    void toggle() => unawaited(command.run(context, ref));

    return MergeSemantics(
      child: Semantics(
        toggled: isOn,
        child: hasLabel
            ? Tooltip(
                message: command.tooltip(context),
                excludeFromSemantics: true,
                child: TextButton.icon(
                  onPressed: toggle,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: _padding,
                    foregroundColor: isOn ? colors.onPrimary : colors.primary,
                    backgroundColor: isOn ? colors.primary : colors.secondaryContainer,
                  ),
                  icon: Icon(command.icon, size: 18),
                  label: Text(command.label(AppLocalizations.of(context))),
                ),
              )
            : IconButton(
                onPressed: toggle,
                isSelected: isOn,
                tooltip: command.tooltip(context),
                style: isOn
                    ? IconButton.styleFrom(
                        foregroundColor: colors.onPrimary,
                        backgroundColor: colors.primary,
                      )
                    : null,
                icon: Icon(command.icon),
              ),
      ),
    );
  }
}
