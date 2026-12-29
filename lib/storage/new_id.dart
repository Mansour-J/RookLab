import 'dart:math' as math;

final _random = math.Random.secure();

/// An identifier with 128 random bits, so that records from different devices never have the same.
String newId() =>
    [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

/// An identifier in the form that other programs expect: a UUID of version 7. It begins with the [time],
/// and the rest is random.
String newUuid(DateTime time) {
  final random = newId();
  final start = time.millisecondsSinceEpoch.toRadixString(16).padLeft(12, '0');
  // Two bits of this digit are fixed.
  final variant = (int.parse(random[0], radix: 16) & 3 | 8).toRadixString(16);
  return [
    start.substring(0, 8),
    start.substring(8),
    '7${random.substring(1, 4)}',
    '$variant${random.substring(4, 7)}',
    random.substring(7, 19),
  ].join('-');
}
