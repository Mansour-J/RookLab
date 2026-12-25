import 'dart:math' as math;

final _random = math.Random.secure();

/// An identifier with 128 random bits, so that records from different devices never have the same.
String newId() =>
    [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
