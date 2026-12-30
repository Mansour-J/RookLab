import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/training/openings.dart';

/// Opens the explorer at an opening, with the board seen from a side. Other features know nothing about it. The app
/// says how.
final openOpeningProvider = Provider<void Function(Opening opening, Side side)>(
  (ref) => throw StateError('openOpeningProvider has no value until the app overrides it.'),
);
