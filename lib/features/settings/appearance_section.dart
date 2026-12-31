import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/app_colors.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/settings/picture_choice.dart';
import 'package:rooklab/features/settings/theme_mode.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The colours of the app, and whether it is light or dark.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = ref.watch(appColorsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceBar(
          choices: [
            (
              value: ThemeMode.system,
              label: l10n.themeSystem,
              icon: Icons.brightness_auto_outlined,
            ),
            (value: ThemeMode.light, label: l10n.themeLight, icon: Icons.light_mode_outlined),
            (value: ThemeMode.dark, label: l10n.themeDark, icon: Icons.dark_mode_outlined),
          ],
          selected: ref.watch(themeModeProvider),
          onSelected: (mode) => unawaited(ref.read(themeModeProvider.notifier).select(mode)),
        ),
        const SizedBox(height: 16),
        SettingTitle(l10n.appColors, value: colors.label(l10n)),
        PictureChoice(
          choices: AppColors.values,
          selected: colors,
          labelOf: (choice) => choice.label(l10n),
          onSelected: ref.read(appColorsProvider.notifier).select,
          builder: (choice) => ColoredBox(
            color:
                (Theme.of(context).brightness == Brightness.light
                        ? AppTheme.light(choice)
                        : AppTheme.dark(choice))
                    .colorScheme
                    .primary,
          ),
        ),
      ],
    );
  }
}

extension AppColorsInWords on AppColors {
  String label(AppLocalizations l10n) => switch (this) {
    AppColors.petrol => l10n.colorPetrol,
    AppColors.blue => l10n.colorBlue,
    AppColors.violet => l10n.colorViolet,
    AppColors.green => l10n.colorGreen,
    AppColors.brown => l10n.colorBrown,
    AppColors.slate => l10n.colorSlate,
    AppColors.paper => l10n.colorPaper,
  };
}
