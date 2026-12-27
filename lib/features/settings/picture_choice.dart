import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';

/// The name of a setting, and more about it. Screen readers read it on its own, before the choices.
class SettingTitle extends StatelessWidget {
  const SettingTitle(this.text, {super.key, this.value, this.explanation});

  final String text;

  /// The name of what is selected, where only pictures show it otherwise.
  final String? value;

  final String? explanation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                text: text,
                style: theme.textTheme.titleMedium,
                children: [if (value case final value?) TextSpan(text: '  $value', style: faint)],
              ),
            ),
            if (explanation case final explanation?) Text(explanation, style: faint),
          ],
        ),
      ),
    );
  }
}

/// Pictures to choose from. They are in one row, or in more if they would be too small to tap.
class PictureChoice<T> extends StatelessWidget {
  const PictureChoice({
    super.key,
    required this.choices,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    required this.builder,
  });

  final List<T> choices;
  final T selected;
  final String Function(T choice) labelOf;
  final Future<void> Function(T choice) onSelected;
  final Widget Function(T choice) builder;

  static const _maxTileSize = 56.0;
  static const _minTileSize = 48.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final most = math.max(1, width ~/ _minTileSize);
      // As many in each row, instead of a few that are left over for the last.
      final columns = (choices.length / (choices.length / most).ceil()).ceil();
      final size = math.min(_maxTileSize, width / columns);
      return Wrap(
        children: [
          for (final choice in choices)
            SizedBox.square(
              dimension: size,
              child: _Tile(
                label: labelOf(choice),
                isSelected: choice == selected,
                onTap: () {
                  unawaited(onSelected(choice));
                  SelectionFeedback.give(context);
                },
                child: builder(choice),
              ),
            ),
        ],
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget child;

  static const _radius = BorderRadius.all(Radius.circular(12));

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    inMutuallyExclusiveGroup: true,
    selected: isSelected,
    // Also what screen readers say.
    child: Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: _radius,
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: _radius,
              border: Border.all(
                color: isSelected ? Theme.of(context).colorScheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(6)),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}
