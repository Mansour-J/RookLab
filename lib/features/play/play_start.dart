import 'package:dartchess/dartchess.dart' show Position, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the next game begins, and the side of the user in it.
typedef PlayStart = ({Position position, Side side});

/// The position from which the user wants to play, or null if they want an ordinary game.
final playStartProvider = NotifierProvider<PlayStartChoice, PlayStart?>(PlayStartChoice.new);

class PlayStartChoice extends Notifier<PlayStart?> {
  @override
  PlayStart? build() => null;

  void select(Position position, Side side) => state = (position: position, side: side);

  void clear() => state = null;
}
