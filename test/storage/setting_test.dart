import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart';

/// Under a key that something else uses in the app, because there are no others.
final _minutesProvider = SettingProvider<int?>(
  () => Setting.free(
    PreferenceKey.playTime,
    read: (text) => text == 'none' ? null : int.parse(text),
    write: (minutes) => minutes == null ? 'none' : '$minutes',
    fallback: 10,
  ),
);

/// As when the app is started again.
Future<ProviderContainer> _open() async {
  final container = ProviderContainer(
    overrides: [preferencesProvider.overrideWithValue(await openPreferences())],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  tearDown(() => SharedPreferencesAsyncPlatform.instance = null);

  test('a free setting is read as it was written', () async {
    storePreferences({});
    for (final minutes in [7, null, 180]) {
      final container = await _open();
      await container.read(_minutesProvider.notifier).select(minutes);
      expect(container.read(_minutesProvider), minutes);
      expect((await _open()).read(_minutesProvider), minutes);
    }
  });

  test('a free setting that cannot be understood is one that nobody has chosen', () async {
    for (final stored in [
      <String, Object>{},
      {PreferenceKey.playTime.storageKey: 'a quarter of an hour'},
      {PreferenceKey.playTime.storageKey: true},
    ]) {
      storePreferences(stored);
      expect((await _open()).read(_minutesProvider), 10, reason: '$stored');
    }
  });
}
