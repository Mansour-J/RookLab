import 'dart:convert';

import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// How the last sheet looked, which the next one begins with. Each has its own text at the top.
final sheetOptionsProvider = SettingProvider<SheetOptions>(
  () => Setting.free(
    PreferenceKey.sheetOptions,
    read: _read,
    write: _write,
    fallback: const SheetOptions(),
  ),
);

extension ChangedOptions on SheetOptions {
  SheetOptions copyWith({
    int? perPage,
    bool? showsPlayers,
    bool? hasLines,
    bool? hasSolutions,
    bool? isSeenFromTurn,
    String? header,
    String? footer,
  }) => SheetOptions(
    perPage: perPage ?? this.perPage,
    showsPlayers: showsPlayers ?? this.showsPlayers,
    hasLines: hasLines ?? this.hasLines,
    hasSolutions: hasSolutions ?? this.hasSolutions,
    isSeenFromTurn: isSeenFromTurn ?? this.isSeenFromTurn,
    header: header ?? this.header,
    footer: footer ?? this.footer,
  );
}

String _write(SheetOptions options) => jsonEncode({
  'perPage': options.perPage,
  'players': options.showsPlayers,
  'lines': options.hasLines,
  'solutions': options.hasSolutions,
  'fromTurn': options.isSeenFromTurn,
  'footer': options.footer,
});

SheetOptions _read(String text) => switch (jsonDecode(text)) {
  {
    'perPage': final int perPage,
    'players': final bool showsPlayers,
    'lines': final bool hasLines,
    'solutions': final bool hasSolutions,
    'fromTurn': final bool isSeenFromTurn,
    'footer': final String footer,
  }
      when SheetOptions.perPageChoices.contains(perPage) =>
    SheetOptions(
      perPage: perPage,
      showsPlayers: showsPlayers,
      hasLines: hasLines,
      hasSolutions: hasSolutions,
      isSeenFromTurn: isSeenFromTurn,
      footer: footer,
    ),
  _ => throw FormatException('No options of a sheet', text),
};
