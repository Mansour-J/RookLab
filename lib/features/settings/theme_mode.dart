import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/app_colors.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// Whether the app is light, dark, or follows the system.
final themeModeProvider = SettingProvider<ThemeMode>(
  () => Setting(
    PreferenceKey.themeMode,
    choices: ThemeMode.values.asNameMap(),
    fallback: ThemeMode.system,
  ),
);

final appColorsProvider = SettingProvider<AppColors>(
  () => Setting(
    PreferenceKey.appColors,
    choices: AppColors.values.asNameMap(),
    fallback: AppColors.petrol,
  ),
);
