import 'package:dartchess/dartchess.dart' show Side;

/// How a game ended for one of the players.
enum GameOutcome {
  won,
  lost,
  drawn;

  /// Null if the game has no result, or it is not known whose game it was.
  static GameOutcome? of(String result, Side? side) => switch ((result, side)) {
    (_, null) => null,
    ('1/2-1/2', _) => drawn,
    ('1-0', Side.white) || ('0-1', Side.black) => won,
    ('1-0', Side.black) || ('0-1', Side.white) => lost,
    _ => null,
  };
}
