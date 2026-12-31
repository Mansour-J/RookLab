import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';

/// Leads to another page, and says in small letters what is new there. All of them on a page look the same, so that none
/// seems to matter more than the others.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.text,
    this.hasArrow = false,
    required this.onTap,
  });

  final IconData icon;
  final Accent accent;
  final String title;
  final String text;

  /// For one that is as wide as the page, where the end is far from the title.
  final bool hasArrow;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.colorScheme.onSurfaceVariant;
    return AsButton(
      child: Card(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(icon, color: accent.of(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 15)),
                      Text(text, style: theme.textTheme.bodySmall?.copyWith(color: faint)),
                    ],
                  ),
                ),
                if (hasArrow) Icon(Icons.chevron_right, color: faint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The heading of some that belong together.
class GroupTitle extends StatelessWidget {
  const GroupTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}
