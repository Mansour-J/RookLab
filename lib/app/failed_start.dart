import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/saved_text.dart';

/// Lets the statistics hear of the [errors], although the app could not be loaded. Otherwise nobody would ever know of
/// what hurts most: that it does not even start.
///
/// It needs only what has to do with that, and above all whether the user has switched it off. Tests pass their own
/// [openText] and [overrides].
Future<void> tellOfFailedStart(
  ErrorLog errors, {
  Future<SavedText> Function(String name) openText = SavedText.open,
  List<Override> overrides = const [],
}) async {
  try {
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        savedStatisticsProvider.overrideWithValue(await openText('statistics.json')),
        countedVersionProvider.overrideWithValue(appVersion),
        databaseProvider.overrideWithValue(openTemporaryDatabase()),
        ...overrides,
      ],
    );
    final statistics = container.read(statisticsProvider.notifier);
    errors.tellTo(
      (report) => statistics
        ..report(report)
        // Nobody looks at an empty window for long.
        ..hurry(),
    );
  } on Object {
    // Whatever kept the app from starting does the same here.
  }
}
