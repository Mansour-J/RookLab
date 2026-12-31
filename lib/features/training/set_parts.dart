import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/folding_line.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/training/set_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzle_sets.dart';

/// How much room each of two columns needs on the pages of sets. A phone held sideways has it, and a tablet held upright
/// has not.
const setColumnWidth = 370.0;

/// Something to do with one or several puzzles: what it is, and the button for it at the side. With large text, the button
/// is below it.
class TaskRow extends StatelessWidget {
  const TaskRow({super.key, required this.child, required this.button, this.onTap});

  final Widget child;

  /// Null if there is nothing to do.
  final Widget? button;

  /// What a tap on the [child] does.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final isRow = button == null || columnsIn(context, constraints.maxWidth, minWidth: 120) > 1;
      final text = Padding(padding: EdgeInsets.fromLTRB(12, 12, 8, isRow ? 12 : 4), child: child);
      final content = onTap == null
          ? text
          : AsButton(
              child: InkWell(onTap: onTap, child: text),
            );
      return isRow
          ? Row(
              children: [
                Expanded(child: content),
                if (button case final button?)
                  Padding(padding: const EdgeInsetsDirectional.only(end: 12), child: button),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                content,
                Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 12), child: button),
              ],
            );
    },
  );
}

/// Says what this is, to somebody who has no set yet.
class SetWelcome extends StatelessWidget {
  const SetWelcome({super.key, required this.onCreate});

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
              const AccentIcon(Icons.style_outlined, accent: Accent.brick, size: 96),
              const SizedBox(height: 24),
              Text(l10n.noSetsYet, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(l10n.aboutSets, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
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

/// The first thing on the page of a set: what to do next, and the button for that.
class NextStepCard extends StatelessWidget {
  const NextStepCard({super.key, required this.title, required this.children, this.button});

  final String title;
  final List<Widget> children;
  final Widget? button;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          ...children,
          if (button case final button?) ...[const SizedBox(height: 16), button],
        ],
      ),
    ),
  );
}

/// The puzzles of a set that need another look, and the button for that. The list of them is behind a line below it.
class LookAgain extends StatefulWidget {
  const LookAgain({
    super.key,
    required this.title,
    required this.count,
    required this.onLook,
    required this.listLabel,
    required this.list,
  });

  final String title;

  /// How many there are.
  final int count;

  final VoidCallback onLook;

  /// What can be done in the [list].
  final String listLabel;
  final Widget list;

  @override
  State<LookAgain> createState() => _LookAgainState();
}

class _LookAgainState extends State<LookAgain> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TaskRow(
              button: FilledButton.tonal(onPressed: widget.onLook, child: Text(l10n.look)),
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  Icon(Icons.replay, color: Accent.brick.of(context)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(widget.title, style: theme.textTheme.titleMedium),
                        Text(
                          l10n.lookWithoutClock(widget.count),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(indent: 16, endIndent: 16),
            FoldingLine(
              label: Text(widget.listLabel),
              isOpen: _isOpen,
              onTap: () => setState(() => _isOpen = !_isOpen),
              child: widget.list,
            ),
          ],
        ),
      ),
    );
  }
}

/// A part of the page of a set, on a card below its [title].
class SetPart extends StatelessWidget {
  const SetPart(this.title, {super.key, this.isFirst = false, required this.child});

  final String title;

  /// Whether nothing is above it in its column.
  final bool isFirst;

  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StatisticsTitle(title, top: isFirst ? 4 : 20),
      Card(child: child),
    ],
  );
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
  const SetGone({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TrainingPage(
      title: l10n.puzzleSets,
      onBack: () => context.go(setsLocation),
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
  const StatisticsTitle(this.text, {super.key, this.top = 28});

  final String text;

  /// How far it is from what is above it.
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 8),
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

/// How it went with each theme.
class ThemeStatistics extends StatelessWidget {
  const ThemeStatistics(this.results, {super.key});

  /// Those that went worst first.
  final List<ThemeResult> results;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (:theme, :solved, :count) in results)
          StatisticsRow(theme.label(l10n), l10n.solvedOf(solved, count)),
      ],
    );
  }

  /// The most important part of the [results].
  static String inShort(AppLocalizations l10n, List<ThemeResult> results) {
    final (:theme, :solved, :count) = results.first;
    return solved == count ? l10n.percent(100) : l10n.weakestTheme(theme.label(l10n));
  }
}
