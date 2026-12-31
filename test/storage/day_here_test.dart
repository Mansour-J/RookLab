import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/day_here.dart';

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
}
