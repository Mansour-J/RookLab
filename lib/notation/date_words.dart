import 'package:rooklab/l10n/app_localizations.dart';

extension DayInWords on DateTime {
  /// The day, such as "Yesterday" or "30 December". The year is only there if it is another one than [now], so without
  /// that it always is.
  String inWords(AppLocalizations l10n, {DateTime? now}) {
    if (now == null || year != now.year && !_isYesterday(now)) return l10n.dayMonthAndYear(this);
    if (month == now.month && day == now.day) return l10n.today;
    return _isYesterday(now) ? l10n.yesterday : l10n.dayAndMonth(this);
  }

  bool _isYesterday(DateTime now) {
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    return year == yesterday.year && month == yesterday.month && day == yesterday.day;
  }
}

/// What a [date] in a game says, which is written as in PGN: `2025.12.30`, or `2025.??.??` if only the year is known.
/// Null if nothing is known. See [DayInWords.inWords] for [now].
String? dateInWords(AppLocalizations l10n, String? date, {DateTime? now}) {
  final known = date?.split('.').takeWhile((part) => !part.contains('?')).toList() ?? const [];
  if (known.isEmpty || known.first.isEmpty) return null;
  final numbers = [for (final part in known) ?int.tryParse(part)];
  switch (numbers) {
    case [final year, final month, final day]:
      final time = DateTime(year, month, day);
      // There is no 31 June.
      if (time.month == month && time.day == day) return time.inWords(l10n, now: now);
    case [final year, final month] when known.length == 2 && month >= 1 && month <= 12:
      return l10n.monthAndYear(DateTime(year, month));
    default:
  }
  return known.join('-');
}
