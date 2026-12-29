import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/play/bot_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/setting.dart';

/// Lets the user choose one of the bots.
class BotPicker extends StatelessWidget {
  const BotPicker(this.setting, {super.key});

  /// Where the choice is kept.
  final SettingProvider<Bot> setting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Bots(Character.values, setting),
        const SizedBox(height: 8),
        Text(
          AppLocalizations.of(context).programsOfThePast,
          style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        _Bots(Classic.values, setting),
      ],
    );
  }
}

/// As many in each row as their names leave room for.
class _Bots extends ConsumerWidget {
  const _Bots(this.bots, this.setting);

  final List<Bot> bots;
  final SettingProvider<Bot> setting;

  static const _most = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(setting);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / _Tile.widthIn(context)).floor().clamp(1, _most);
        return Wrap(
          children: [
            for (final bot in bots)
              SizedBox(
                width: constraints.maxWidth / columns,
                child: _Tile(
                  bot,
                  isSelected: bot == selected,
                  onTap: () {
                    unawaited(ref.read(setting.notifier).select(bot));
                    SelectionFeedback.give(context);
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.bot, {required this.isSelected, required this.onTap});

  final Bot bot;
  final bool isSelected;
  final VoidCallback onTap;

  static const _radius = BorderRadius.all(Radius.circular(12));
  static const _margin = 2.0;
  static const _padding = 6.0;

  static TextStyle? _styleIn(BuildContext context) => Theme.of(context).textTheme.labelMedium;

  /// What every tile needs, so that all of them can be equally wide.
  static double widthIn(BuildContext context) {
    final painter = TextPainter(
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    );
    var widest = 0.0;
    for (final bot in <Bot>[...Character.values, ...Classic.values]) {
      painter
        ..text = TextSpan(text: bot.title, style: _styleIn(context))
        ..layout();
      widest = math.max(widest, painter.width);
    }
    painter.dispose();
    return widest + 2 * (_margin + _padding);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AsButton(
      isSelected: isSelected,
      child: Padding(
        padding: const EdgeInsets.all(_margin),
        child: Material(
          color: isSelected ? colors.secondaryContainer : Colors.transparent,
          borderRadius: _radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _padding, vertical: 8),
              child: Column(
                children: [
                  AccentIcon(bot.icon, accent: bot.accent),
                  const SizedBox(height: 6),
                  Text(
                    bot.title,
                    textAlign: TextAlign.center,
                    style: _styleIn(
                      context,
                    )?.copyWith(color: isSelected ? colors.onSecondaryContainer : colors.onSurface),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
