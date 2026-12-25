/// How much time there was to think.
enum GameSpeed {
  bullet,
  blitz,
  rapid,
  classical,

  /// Days for each move.
  correspondence;

  /// Reads the `TimeControl` tag of a PGN, such as `180+2` or `1/86400`. Null if that says nothing.
  ///
  /// The limits are those of Lichess, for a game of forty moves.
  static GameSpeed? of(String? timeControl) {
    if (timeControl == null) return null;
    if (RegExp(r'^1/\d+$').hasMatch(timeControl)) return correspondence;
    final match = RegExp(r'^(\d+)(?:\+(\d+))?$').firstMatch(timeControl);
    if (match == null) return null;
    return switch (int.parse(match[1]!) + 40 * int.parse(match[2] ?? '0')) {
      < 180 => bullet,
      < 480 => blitz,
      < 1500 => rapid,
      _ => classical,
    };
  }
}
