import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/settings/mark_switch.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';

/// Where the user chooses what is pointed out on boards, and on which of them.
class MarksScreen extends ConsumerWidget {
  const MarksScreen({super.key});

  static const _maxContentWidth = 560.0;

  /// The pages with examples, below this one.
  static const threats = 'threats';
  static const keyElements = 'key-elements';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final MarkSettings(:places) = ref.watch(markSettingsProvider);
    // More than one page leads here, and there is a page of examples below each.
    final here = GoRouterState.of(context).uri.path;

    Widget text(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.marks)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            padding: EdgeInsets.symmetric(
              horizontal: math.max(0, (constraints.maxWidth - _maxContentWidth) / 2),
              vertical: 8,
            ),
            children: [
              text(l10n.aboutMarks),
              _Heading(l10n.whereMarks),
              for (final (place, title, subtitle) in [
                (MarkPlace.playing, l10n.whilePlaying, l10n.explainMarksWhilePlaying),
                (MarkPlace.analysing, l10n.whenAnalysing, l10n.explainWhenAnalysing),
                (MarkPlace.retrying, l10n.whenRetrying, null),
              ])
                SwitchTile(
                  title: Text(title),
                  subtitle: subtitle == null ? null : Text(subtitle),
                  value: places.contains(place),
                  onChanged: (isOn) =>
                      unawaited(ref.read(markSettingsProvider.notifier).show(place, isOn: isOn)),
                ),
              for (final (title, about, kinds, examples) in [
                (l10n.threats, l10n.aboutThreats, MarkKind.threats, threats),
                (l10n.keyElements, l10n.aboutKeyElements, MarkKind.keyElements, keyElements),
              ]) ...[
                _Heading(title),
                text(about),
                ListTile(
                  leading: const Icon(Icons.school_outlined),
                  title: Text(l10n.showExamples),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('$here/$examples'),
                ),
                for (final kind in kinds) MarkSwitch(kind),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Semantics(
        container: true,
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
        ),
      ),
    );
  }
}
