import 'package:material_ui/material_ui.dart';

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
