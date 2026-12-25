import 'package:material_ui/material_ui.dart';

/// Something to know before going on, in a dialog.
class Notice extends StatelessWidget {
  const Notice.error(this.text, {super.key}) : isError = true;
  const Notice.warning(this.text, {super.key}) : isError = false;

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError ? theme.colorScheme.error : theme.colorScheme.tertiary;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(isError ? Icons.error_outline : Icons.info_outline, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(color: isError ? color : null),
            ),
          ),
        ],
      ),
    );
  }
}
