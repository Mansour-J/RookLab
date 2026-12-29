import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart' show storePreferences;

void main() {
  Future<ProviderContainer> open(Map<String, String> settings) async {
    storePreferences(settings);
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    final container = ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(await openPreferences())],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// The kind of report that the button makes, and the limits of both.
  (ReportKind, EngineLimit, EngineLimit) read(ProviderContainer container) => (
    container.read(reportKindProvider),
    container.read(ReportKind.quick.limitProvider),
    container.read(ReportKind.deep.limitProvider),
  );

  const usual = (ReportKind.quick, EngineLimit(depth: 16), EngineLimit(depth: 20));

  test('a report is quick until something else is chosen', () async {
    final container = await open({});
    expect(read(container), usual);
    const limit = EngineLimit(time: Duration(milliseconds: 500));
    await container.read(ReportKind.quick.limitProvider.notifier).select(limit);
    expect(
      container.read(preferencesProvider).getString(PreferenceKey.quickLimit.storageKey),
      'movetime 500',
    );
  });

  test('the button does what it did before with the depth of version 1.8.0', () async {
    for (final (depth, expected) in const [
      ('12', (ReportKind.quick, EngineLimit(depth: 12), EngineLimit(depth: 20))),
      ('16', usual),
      ('20', (ReportKind.deep, EngineLimit(depth: 16), EngineLimit(depth: 20))),
      ('nonsense', usual),
    ]) {
      expect(read(await open({'engine.gameDepth': depth})), expected, reason: depth);
    }
  });

  test('what is chosen now counts for more than that', () async {
    final container = await open({
      'engine.gameDepth': '20',
      'engine.reportKind': 'quick',
      'engine.quickLimit': 'nodes 500000',
      'engine.deepLimit': 'movetime 30000',
    });
    expect(read(container), const (
      ReportKind.quick,
      EngineLimit(nodes: 500000),
      EngineLimit(time: Duration(seconds: 30)),
    ));
  });

  test('a limit that nobody can choose is not used', () async {
    for (final text in ['depth 99', 'nodes 1', 'movetime 3600000', 'infinite', '']) {
      expect(
        read(await open({'engine.quickLimit': text, 'engine.deepLimit': text})),
        usual,
        reason: text,
      );
    }
  });

  test('every kind of limit has a usual value that can be chosen', () {
    for (final limit in LimitKind.values) {
      for (final kind in ReportKind.values) {
        expect(limit.choices, contains(limit.usualFor(kind)));
      }
      expect(limit.choices.map(LimitKind.of).toSet(), {limit});
    }
  });
}
