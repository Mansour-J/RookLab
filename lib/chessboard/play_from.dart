import 'package:dartchess/dartchess.dart' show Position, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lets the user play as [Side] against the computer from a position. Other features know nothing about
/// the Play screen. The app says how.
final playFromProvider = Provider<void Function(Position position, Side side)>(
  (ref) => throw StateError('playFromProvider has no value until the app overrides it.'),
);
