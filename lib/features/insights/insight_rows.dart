import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/features/insights/insights_scope.dart';
import 'package:rooklab/insights/topic.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.explanation});

  final String text;
  final String? explanation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(text, style: theme.textTheme.titleMedium)),
          if (explanation case final explanation?)
            Text(
              explanation,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// How often something happened, next to the others of its kind. Leads to the games.
class CountRow extends StatelessWidget {
  const CountRow(this.label, {super.key, required this.count, required this.most, this.topic});

  final String label;
  final int count;

  /// The highest count among its kind, for the length of the bar.
  final int most;

  final Topic? topic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AsButton(
      child: InkWell(
        onTap: count == 0 || topic == null
            ? null
            : () => context.go(InsightsScope.of(context).locationOf(topic!)),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.hasMouse ? 44 : 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: theme.textTheme.bodyMedium),
                      const SizedBox(height: 4),
                      ExcludeSemantics(
                        child: ClipRRect(
                          borderRadius: const BorderRadius.all(Radius.circular(3)),
                          child: LinearProgressIndicator(
                            value: most == 0 ? 0 : count / most,
                            minHeight: 6,
                            color: colors.primary,
                            backgroundColor: colors.surfaceContainerHighest,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '$count',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (topic != null) Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Something that is worth knowing, in words. Leads to the games.
class FindingCard extends StatelessWidget {
  const FindingCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
    required this.topic,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String text;
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: AsButton(
        child: InkWell(
          onTap: () => context.go(InsightsScope.of(context).locationOf(topic)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The rows of a section, below its title.
class SectionCard extends StatelessWidget {
  const SectionCard(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  );
}

/// A fact with one or two numbers.
class NumberRow extends StatelessWidget {
  const NumberRow(
    this.label,
    this.values, {
    super.key,
    this.detail,
    this.isMarked = false,
    this.semanticValue,
  });

  final String label;
  final String? detail;
  final List<String> values;

  /// Whether it stands out from the others.
  final bool isMarked;

  final String? semanticValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: isMarked ? FontWeight.w700 : null,
                    ),
                  ),
                  if (detail case final detail?)
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            for (final (index, value) in values.indexed)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: values.length > 1 ? 52 : 0),
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    semanticsLabel: semanticValue == null
                        ? null
                        : (index == 0 ? semanticValue : ''),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: isMarked ? FontWeight.w700 : null,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
