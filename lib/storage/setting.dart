import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/preferences.dart';

typedef SettingProvider<T> = NotifierProvider<Setting<T>, T>;

/// Called when the user has chosen something. Overridden in `app/connections.dart`.
final onSettingChosenProvider = Provider<void Function(PreferenceKey key)>((ref) => (_) {});

/// Something the user can choose, which is kept in the preferences.
class Setting<T> extends Notifier<T> {
  /// One of a few things that are known from the start.
  Setting(this._key, {required this.choices, required this.fallback}) : _read = null, _write = null;

  /// Something that no list can hold, such as a name. [read] understands what [write] writes, and throws a
  /// [FormatException] for anything else.
  Setting.free(
    this._key, {
    required T Function(String text) this._read,
    required String Function(T value) this._write,
    required this.fallback,
  }) : choices = const {};

  final PreferenceKey _key;
  final T Function(String text)? _read;
  final String Function(T value)? _write;

  /// What can be chosen, by the name it is stored under. Changing a name loses the setting for everybody
  /// who chose it. Empty if it is [Setting.free].
  final Map<String, T> choices;

  /// Used until something is chosen, and when what is stored cannot be understood.
  final T fallback;

  @override
  T build() {
    ref.watch(restoredProvider);
    final stored = ref.watch(preferencesProvider).get(_key.storageKey);
    if (_read case final read?) {
      try {
        return stored is String ? read(stored) : fallback;
      } on FormatException {
        return fallback;
      }
    }
    // A choice can be null.
    return choices.containsKey(stored) ? choices[stored] as T : fallback;
  }

  Future<void> select(T choice) {
    ref.read(onSettingChosenProvider)(_key);
    state = choice;
    final text = _write?.call(choice) ?? choices.keys.firstWhere((name) => choices[name] == choice);
    return ref.read(preferencesProvider).setString(_key.storageKey, text);
  }
}
