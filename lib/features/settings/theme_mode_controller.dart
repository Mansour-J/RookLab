import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/storage/preferences.dart';

/// Whether the app is light, dark, or follows the system.
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  static final _key = PreferenceKey.themeMode.storageKey;

  /// The stored choice. Anything that is not one of ours counts as no choice.
  @override
  ThemeMode build() =>
      ThemeMode.values.asNameMap()[ref.watch(preferencesProvider).get(_key)] ?? ThemeMode.system;

  Future<void> select(ThemeMode mode) {
    state = mode;
    return ref.read(preferencesProvider).setString(_key, mode.name);
  }
}
