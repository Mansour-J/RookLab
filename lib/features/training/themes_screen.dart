import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/progress_parts.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/theme_progress.dart';

/// All themes, with how their puzzles went. Each leads to more of them.
class ThemesScreen extends ConsumerWidget {
  const ThemesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final themes = ref.watch(themeProgressProvider);
    Widget part(String? title, List<ThemeResult> results) => ProgressPart(
      title: title,
      padding: 0,
      children: [
        InColumns(
          minWidth: 320,
          max: 2,
          children: [for (final result in results) ThemeRow(result)],
        ),
      ],
    );
    return TrainingPage(
      title: l10n.byTheme,
      width: PageWidth.full,
      onBack: () => context.go(progressLocation),
      backLabel: l10n.back,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        children: [
          if (themes.tried.isNotEmpty) part(null, themes.tried),
          if (themes.hardlyTried.isNotEmpty) part(l10n.hardlyTried, themes.hardlyTried),
        ],
      ),
    );
  }
}
