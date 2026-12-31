/// The day on which a game was played, as in PGN, from its tags `Date`, `UTCDate` and `UTCTime`. On this device, if
/// the time is known too: 25 December at 22:00 is already the 26th in Auckland.
///
/// Some files have the time of something else there, such as when somebody has copied an old game. That is on another
/// day, and does not count.
String? gameDay(String? date, String? utcDate, String? utcTime) =>
    date != null && date == utcDate && utcTime != null ? dayHere('$date $utcTime') : date;

/// The day on this device of a moment such as `2025.12.25 22:00:00`, which is in UTC. Without a time, it stays the day
/// that is there.
String dayHere(String moment) {
  final day = moment.split(' ').first;
  final match = _moment.firstMatch(moment);
  if (match == null) return day;
  final [year, month, date, hour, minute, second] = [
    for (var i = 1; i <= 6; i++) int.parse(match[i]!),
  ];
  return pgnDay(DateTime.utc(year, month, date, hour, minute, second).toLocal());
}

/// The day of a [time], as in PGN.
String pgnDay(DateTime time) {
  String two(int number) => '$number'.padLeft(2, '0');
  return '${time.year}.${two(time.month)}.${two(time.day)}';
}

final _moment = RegExp(r'^(\d{4})\.(\d\d)\.(\d\d) (\d\d):(\d\d):(\d\d)$');
