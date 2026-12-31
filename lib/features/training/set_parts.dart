import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzle_sets.dart';

/// All sets of one kind, and a button to make another.
class SetList extends StatelessWidget {
  const SetList({super.key, required this.entries, required this.onCreate});

  final List<Widget> entries;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 24),
    children: [
      InColumns(minWidth: 320, max: 2, children: entries),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: Text(AppLocalizations.of(context).newSet),
          ),
        ),
      ),
    ],
  );
}

/// A set in the list of all of them.
class SetEntry extends StatelessWidget {
  const SetEntry({
    super.key,
    required this.ring,
    required this.name,
    required this.contents,
    required this.status,
    required this.isWaiting,
    required this.onTap,
  });

  /// How far the user is with it.
  final Widget ring;

  final String name;
  final String contents;
  final String status;

  /// Whether there is something to do with it now.
  final bool isWaiting;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AsButton(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: AppTheme.cardRadius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                ring,
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        contents,
                        style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        status,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: isWaiting ? colors.primary : colors.onSurfaceVariant,
                          fontWeight: isWaiting ? FontWeight.w700 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Says what this is, to somebody who has no set yet.
class SetWelcome extends StatelessWidget {
  const SetWelcome({super.key, required this.icon, required this.text, required this.onCreate});

  final Widget icon;
  final String text;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              icon,
              const SizedBox(height: 24),
              Text(l10n.noSetsYet, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add),
                label: Text(l10n.createSet),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What else can be done with something, behind three dots.
class MoreMenu extends StatelessWidget {
  const MoreMenu(this.actions, {super.key});

  final List<({IconData icon, String label, VoidCallback onPressed})> actions;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final (:icon, :label, :onPressed) in actions)
        AsButton(
          child: MenuItemButton(onPressed: onPressed, leadingIcon: Icon(icon), child: Text(label)),
        ),
    ],
    builder: (context, menu, _) => IconButton(
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      tooltip: AppLocalizations.of(context).moreActions,
      icon: const Icon(Icons.more_vert),
    ),
  );
}

/// Instead of a set that was deleted.
class SetGone extends StatelessWidget {
  const SetGone({super.key, required this.title, required this.onBack});

  final String title;

  /// Leads to the sets that are there.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TrainingPage(
      title: title,
      onBack: onBack,
      backLabel: l10n.backToSets,
      child: TrainingMessage(l10n.setGone, icon: Icons.error_outline),
    );
  }
}

/// Lets the user change the name of a set. Without one, it keeps what it had.
class SetNameField extends StatefulWidget {
  const SetNameField(this.name, {super.key, required this.onChanged});

  final String? name;
  final ValueChanged<String> onChanged;

  @override
  State<SetNameField> createState() => _SetNameFieldState();
}

class _SetNameFieldState extends State<SetNameField> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _name,
    decoration: InputDecoration(labelText: AppLocalizations.of(context).setName),
    onChanged: (name) {
      if (name.trim().isNotEmpty) widget.onChanged(name.trim());
    },
  );
}

/// Above a part of the statistics.
class StatisticsTitle extends StatelessWidget {
  const StatisticsTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// Something and its number.
class StatisticsRow extends StatelessWidget {
  const StatisticsRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 16),
          Text(value, style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    ),
  );
}

/// How it went with each theme. Nothing at all without any.
class ThemeStatistics extends StatelessWidget {
  const ThemeStatistics(this.results, {super.key, required this.title});

  final List<ThemeResult> results;
  final String title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (results.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(title),
        for (final (:theme, :solved, :count) in results)
          StatisticsRow(theme.label(l10n), l10n.solvedOf(solved, count)),
      ],
    );
  }
}
