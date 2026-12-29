import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/new_id.dart';

void main() {
  test('a UUID says which version it is, and when it was made', () {
    final time = DateTime.utc(2026, 1, 2, 3, 4, 5, 678);
    final ids = {for (var i = 0; i < 100; i++) newUuid(time)};
    expect(ids, hasLength(100));
    for (final id in ids) {
      expect(id, matches(r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'));
      final milliseconds = int.parse(id.replaceAll('-', '').substring(0, 12), radix: 16);
      expect(milliseconds, time.millisecondsSinceEpoch);
    }
    expect(newUuid(time).compareTo(newUuid(time.add(const Duration(milliseconds: 1)))), isNegative);
  });
}
