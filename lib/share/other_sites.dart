import 'package:dartchess/dartchess.dart';

/// Where to look at a position on Lichess, with [side] at the bottom.
Uri onLichess(Position position, Side side) => Uri(
  scheme: 'https',
  host: 'lichess.org',
  path: '/analysis/standard/${position.fen.replaceAll(' ', '_')}',
  queryParameters: side == Side.black ? const {'color': 'black'} : null,
);

/// The same on Chess.com.
Uri onChessCom(Position position, Side side) => Uri.https('www.chess.com', '/analysis', {
  'fen': position.fen,
  if (side == Side.black) 'flip': 'true',
});

/// What YouTube finds about an [opening].
Uri videosAbout(String opening) =>
    Uri.https('www.youtube.com', '/results', {'search_query': 'chess $opening'});
