import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_day.dart';

void main() {
  test('says on which day something was on this device', () {
    // Wherever this runs, one of them is on another day than for the site, unless its time is that of the site.
    for (final hour in [0, 1, 12, 22, 23]) {
      final moment = DateTime.utc(2025, 12, 31, hour, 30).toLocal();
      expect(
        dayHere('2025.12.31 ${'$hour'.padLeft(2, '0')}:30:00'),
        '${moment.year}.${'${moment.month}'.padLeft(2, '0')}.${'${moment.day}'.padLeft(2, '0')}',
      );
    }
  });

  test('stays the day that is there without a time', () {
    expect(dayHere('2025.12.31'), '2025.12.31');
    expect(dayHere('2025.??.??'), '2025.??.??');
    expect(dayHere('2025.12.31 noon'), '2025.12.31');
    expect(dayHere(''), '');
  });

  test('takes the time only if it is that of the game', () {
    const day = '2025.12.25';
    expect(gameDay(day, day, '22:00:00'), pgnDay(DateTime.utc(2025, 12, 25, 22).toLocal()));
    // Somebody has copied this game more than a hundred years later.
    expect(gameDay('1858.11.02', '2020.04.17', '22:00:00'), '1858.11.02');
    expect(gameDay('????.??.??', '2020.04.17', '22:00:00'), '????.??.??');
    expect(gameDay(null, day, '22:00:00'), isNull);
    expect(gameDay(day, day, null), day);
    expect(gameDay(day, null, '22:00:00'), day);
  });
}
