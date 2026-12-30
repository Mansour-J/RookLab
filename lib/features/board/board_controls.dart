import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/board/board_command.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Steps through the game, turns the board around, and turns the engine on.
class BoardControls extends StatelessWidget {
  const BoardControls({super.key});

  static const _steps = [
    BoardCommand.toStart,
    BoardCommand.back,
    BoardCommand.forward,
    BoardCommand.toEnd,
  ];

  /// Buttons with a name of their own, where there is enough room for them.
  static const actions = [BoardCommand.analyse, BoardCommand.draw];

  static const _padding = 4.0;

  /// What a panel needs to have room for the [actions] besides the moves and the engine.
  static const _minHeightForActions = 500.0;

  /// Whether the switch of the engine leaves room for turning the board in a row of this [width]. If not, that is in
  /// the menu.
  static bool hasFlip(BuildContext context, double width) =>
      _EngineSwitch.widthOf(context) <=
      width - 2 * _padding - (_steps.length + 1) * (context.hasMouse ? 40 : 48);

  /// Whether the [actions] are here, and not in the menu.
  static bool hasActions(BuildContext context) => switch (BoardPlace.of(context)) {
    BoardPlace(isBeside: true, :final height) => height >= _minHeightForActions,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final buttons = Padding(
      padding: const EdgeInsets.symmetric(horizontal: _padding),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            for (final command in [
              ..._steps,
              if (hasFlip(context, constraints.maxWidth + 2 * _padding)) BoardCommand.flip,
            ])
              Expanded(child: BoardCommandButton(command)),
            ConstrainedBox(
              // With very large text, the switch gets smaller rather than the others.
              constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
              child: const FittedBox(fit: BoxFit.scaleDown, child: _EngineSwitch()),
            ),
          ],
        ),
      ),
    );
    if (!hasActions(context)) return buttons;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
          child: Row(
            children: [for (final command in actions) Expanded(child: _NamedCommand(command))],
          ),
        ),
        buttons,
      ],
    );
  }
}

class _NamedCommand extends ConsumerWidget {
  const _NamedCommand(this.command);

  final BoardCommand command;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Tooltip(
    message: command.tooltip(context),
    excludeFromSemantics: true,
    child: TextButton.icon(
      onPressed: ref.watch(boardControllerProvider.select(command.isPossible))
          ? () => unawaited(command.run(context, ref))
          : null,
      icon: Icon(command.icon, size: 20),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(command.label(AppLocalizations.of(context))),
      ),
    ),
  );
}

class _EngineSwitch extends ConsumerWidget {
  const _EngineSwitch();

  static const _padding = EdgeInsets.symmetric(horizontal: 12);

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
    return MergeSemantics(
      child: Semantics(
        toggled: isOn,
        child: Tooltip(
          message: command.tooltip(context),
          excludeFromSemantics: true,
          child: OutlinedButton.icon(
            onPressed: () => unawaited(command.run(context, ref)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: _padding,
              foregroundColor: isOn ? colors.onPrimaryContainer : colors.onSurface,
              backgroundColor: isOn ? colors.primaryContainer : Colors.transparent,
              // Of the same width in both, so that nothing moves.
              side: BorderSide(color: isOn ? colors.primaryContainer : colors.outline),
            ),
            icon: Icon(isOn ? Icons.check : command.icon, size: 18),
            label: Text(command.label(AppLocalizations.of(context))),
          ),
        ),
      ),
    );
  }
}
