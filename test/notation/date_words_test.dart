import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/notation/date_words.dart';

void main() {
  // In the app Flutter does it.
  setUpAll(initializeDateFormatting);

  final l10n = AppLocalizationsEn();

  test('a day is written in words, with the year if it is another one', () {
    final now = DateTime(2025, 12, 31, 9);
    for (final (day, words) in [
      (DateTime(2025, 12, 31, 23), 'Today'),
      (DateTime(2025, 12, 30, 1), 'Yesterday'),
      (DateTime(2025, 12, 29), '29 December'),
      (DateTime(2025), '1 January'),
      (DateTime(2024, 12, 31), '31 December 2024'),
      (DateTime(2026), '1 January 2026'),
    ]) {
      expect(day.inWords(l10n, now: now), words);
    }
    expect(DateTime(2025, 12, 31).inWords(l10n, now: DateTime(2026)), 'Yesterday');
    expect(DateTime(2025, 12, 30).inWords(l10n), '30 December 2025');
  });

  test('a game says as much as is known about its day', () {
    final now = DateTime(2025, 12, 31);
    for (final (date, words) in [
      ('2025.12.30', 'Yesterday'),
      ('2025.03.04', '4 March'),
      ('1858.11.02', '2 November 1858'),
      ('2025.12.??', 'December 2025'),
      ('1858.??.??', '1858'),
      ('1858', '1858'),
      ('????.??.??', null),
      ('', null),
      (null, null),
      // No such day.
      ('2025.06.31', '2025-06-31'),
      ('2025.13.??', '2025-13'),
      ('long ago', 'long ago'),
    ]) {
      expect(dateInWords(l10n, date, now: now), words, reason: date);
    }
  });
}
