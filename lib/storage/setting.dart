import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/preferences.dart';

typedef SettingProvider<T> = NotifierProvider<Setting<T>, T>;

/// Called when the user has chosen something. Overridden in `app/connections.dart`.
final onSettingChosenProvider = Provider<void Function(PreferenceKey key)>((ref) => (_) {});

/// Something the user can choose, which is kept in the preferences.
class Setting<T> extends Notifier<T> {
  Setting(this._key, {required this.choices, required this.fallback});

  final PreferenceKey _key;

  /// What can be chosen, by the name it is stored under. Changing a name loses the setting for everybody
  /// who chose it.
  final Map<String, T> choices;

  /// Used until something is chosen, and when what is stored is not one of the [choices].
  final T fallback;

  @override
  T build() {
    ref.watch(restoredProvider);
    final name = ref.watch(preferencesProvider).get(_key.storageKey);
    // A choice can be null.
    return choices.containsKey(name) ? choices[name] as T : fallback;
  }

  Future<void> select(T choice) {
    ref.read(onSettingChosenProvider)(_key);
    state = choice;
    final name = choices.keys.firstWhere((name) => choices[name] == choice);
    return ref.read(preferencesProvider).setString(_key.storageKey, name);
  }
}
