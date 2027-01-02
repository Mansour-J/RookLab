import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

// How the user likes to read.

enum BookTextSize {
  small(0.9),
  normal(1),
  large(1.2),
  veryLarge(1.45);

  const BookTextSize(this.scale);

  final double scale;
}

final bookTextSizeProvider = SettingProvider<BookTextSize>(
  () => Setting(
    PreferenceKey.bookTextSize,
    choices: BookTextSize.values.asNameMap(),
    fallback: BookTextSize.normal,
  ),
);

/// How many seconds a position stays when the book turns its own pages.
final bookPaceProvider = SettingProvider<int>(
  () =>
      Setting(PreferenceKey.bookPace, choices: const {'1': 1, '2': 2, '4': 4, '8': 8}, fallback: 2),
);

/// Whether it also goes through the variations then.
final bookPlaysVariationsProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.bookPlaysVariations,
    choices: const {'on': true, 'off': false},
    fallback: false,
  ),
);

/// Whose moves the user wants to find.
enum BookGuesses { both, white, black }

final bookGuessesProvider = SettingProvider<BookGuesses>(
  () => Setting(
    PreferenceKey.bookGuesses,
    choices: BookGuesses.values.asNameMap(),
    fallback: BookGuesses.both,
  ),
);

/// Whether the reader has said how to turn the pages.
final bookTurningExplainedProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.bookTurningExplained,
    choices: const {'on': true, 'off': false},
    fallback: false,
  ),
);

// For books with pages.

/// Whether the pages are dark, so that they do not blind anybody at night.
final darkPagesProvider = SettingProvider<bool>(
  () =>
      Setting(PreferenceKey.darkPages, choices: const {'on': true, 'off': false}, fallback: false),
);

/// How large the pages are. 1 is as wide as the window, or as is comfortable in a large one.
final documentZoomProvider = SettingProvider<double>(
  () => Setting.free(
    PreferenceKey.documentZoom,
    read: double.parse,
    write: (zoom) => '$zoom',
    fallback: 1,
  ),
);

/// How much of the room the board has beside a page, from 0 to 1.
final documentBoardSizeProvider = SettingProvider<double>(
  () => Setting.free(
    PreferenceKey.documentBoardSize,
    read: double.parse,
    write: (size) => '$size',
    fallback: 0.44,
  ),
);
