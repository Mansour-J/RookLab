import 'dart:ui' show PlatformDispatcher, Size;

import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// What is in the printer.
enum Paper {
  a4(Size(595.28, 841.89)),
  letter(Size(612, 792));

  const Paper(this.size);

  /// In points, of which an inch has 72.
  final Size size;

  /// Countries where nobody has A4.
  static const _withLetter = {'US', 'CA', 'MX', 'CL', 'CO', 'VE', 'PH', 'GT', 'CR', 'PA', 'DO'};

  /// What people have in [country].
  static Paper usualIn(String? country) => _withLetter.contains(country) ? letter : a4;
}

final paperProvider = SettingProvider<Paper>(
  () => Setting(
    PreferenceKey.sheetPaper,
    choices: Paper.values.asNameMap(),
    fallback: Paper.usualIn(PlatformDispatcher.instance.locale.countryCode),
  ),
);
