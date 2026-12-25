/// The address of a game on Lichess or Chess.com, from its tags. Null if it is from elsewhere.
///
/// Chapters of studies can share an address, so those do not count.
String? linkOf(Map<String, String> tags) {
  if (_lichessGame.firstMatch(tags['Site'] ?? '')?[1] case final id?) {
    return 'https://lichess.org/$id';
  }
  final link = tags['Link'];
  return link != null && link.startsWith('https://www.chess.com/game/') ? link : null;
}

/// The API writes `game/` in front of the identifier, the page of a game does not.
final _lichessGame = RegExp(r'^https://lichess\.org/(?:game/)?([0-9A-Za-z]{8})$');
