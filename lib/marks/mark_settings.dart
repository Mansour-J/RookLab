import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// Where marks can be seen. Puzzles, openings, traps and books are not among them, because marks would give
/// the answer away.
enum MarkPlace {
  playing,

  /// The analysis board and the report of a game.
  analysing,

  /// Looking for something better than a mistake.
  retrying,
}

/// What the user wants to have marked, and where.
@immutable
final class MarkSettings {
  const MarkSettings({required this.kinds, required this.places});

  final Set<MarkKind> kinds;
  final Set<MarkPlace> places;

  /// What is marked in this [place].
  Set<MarkKind> at(MarkPlace place) => places.contains(place) ? kinds : const {};
}

final markSettingsProvider = NotifierProvider<MarkSettingsController, MarkSettings>(
  MarkSettingsController.new,
);

class MarkSettingsController extends Notifier<MarkSettings> {
  @override
  MarkSettings build() {
    final kinds = {
      ...ref.watch(_kindsProvider),
      if (ref.watch(threatIsShownProvider)) MarkKind.bestMove,
    };
    return MarkSettings(
      kinds: kinds,
      // Whoever turns on a kind before a place wants to see something. The analysis board is where the best
      // move of the other side has always been shown.
      places:
          ref.watch(_placesProvider) ?? (kinds.isEmpty ? const {} : const {MarkPlace.analysing}),
    );
  }

  Future<void> turn(MarkKind kind, {required bool isOn}) {
    // It is older than the others, and has a setting of its own.
    if (kind == MarkKind.bestMove) return ref.read(threatIsShownProvider.notifier).select(isOn);
    return ref
        .read(_kindsProvider.notifier)
        .select(_with(ref.read(_kindsProvider), kind, isOn: isOn));
  }

  /// Turns on [kind] so that it is seen in this [place], also if the user only wanted marks elsewhere.
  Future<void> turnOnAt(MarkPlace place, MarkKind kind) async {
    await turn(kind, isOn: true);
    if (!state.places.contains(place)) await show(place, isOn: true);
  }

  Future<void> show(MarkPlace place, {required bool isOn}) =>
      ref.read(_placesProvider.notifier).select(_with(state.places, place, isOn: isOn));

  static Set<T> _with<T>(Set<T> all, T one, {required bool isOn}) => {
    for (final other in all)
      if (other != one) other,
    if (isOn) one,
  };
}

final _kindsProvider = SettingProvider<Set<MarkKind>>(
  () => Setting.free(
    PreferenceKey.markKinds,
    read: (text) => _named(text, MarkKind.values),
    write: _names,
    fallback: const {},
  ),
);

/// Null until the user has chosen.
final _placesProvider = SettingProvider<Set<MarkPlace>?>(
  () => Setting.free(
    PreferenceKey.markPlaces,
    read: (text) => _named(text, MarkPlace.values),
    write: (places) => _names(places!),
    fallback: null,
  ),
);

String _names(Set<Enum> values) => values.map((value) => value.name).join(',');

/// A name that is not known, say from a later version, is left out.
Set<T> _named<T extends Enum>(String text, List<T> values) {
  final names = text.split(',').toSet();
  return {
    for (final value in values)
      if (names.contains(value.name)) value,
  };
}
