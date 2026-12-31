import 'package:material_ui/material_ui.dart';

/// How much of something is done, as a ring around a short text.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.value, required this.text, required this.label});

  /// From 0 to 1.
  final double value;

  final String text;

  /// The same in words, for screen readers.
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: value.clamp(0, 1),
                strokeWidth: 5,
                strokeCap: StrokeCap.round,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
            // The size of the ring does not change with the size of the text.
            MediaQuery.withNoTextScaling(child: Text(text, style: theme.textTheme.labelMedium)),
          ],
        ),
      ),
    );
  }
}
