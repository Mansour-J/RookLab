/// A book that anybody may have, and that the app can download. `tool/build_books.py` makes the files.
///
/// To change one, publish it in a new release under a new name: the versions of the app that are already out
/// still ask for the old one.
enum FreeBook {
  chessFundamentals(
    'Chess Fundamentals',
    author: 'José Raúl Capablanca',
    year: 1921,
    file: 'chess-fundamentals.pgn',
    games: 98,
    bytes: 194801,
    sha256: 'f1a4b9f577c16bcfd8abc0d7e12f660846dd6425db0158e18c93926e70c75eda',
  ),
  blueBook(
    'The Blue Book of Chess',
    author: 'Howard Staunton',
    year: 1910,
    file: 'blue-book-of-chess.pgn',
    games: 85,
    bytes: 71606,
    sha256: '49a7be34f97ff5e84a40803e6de6d214b6a0d8cf1d802862a245f8699cb3419a',
  ),
  famousGames(
    'Famous Games and World Championships',
    author: 'Wikimedia',
    file: 'famous-games.pgn',
    games: 99,
    bytes: 87958,
    sha256: '7ce056c00998d9e47b179b083c81f87c020c6eaeebf2294e089d6c604292c18a',
    licence: 'CC BY-SA 4.0',
  );

  const FreeBook(
    this.title, {
    required this.author,
    this.year,
    required this.file,
    required this.games,
    required this.bytes,
    required this.sha256,
    this.licence,
  });

  /// The same in every language, as is the [author].
  final String title;
  final String author;
  final int? year;
  final String file;
  final int games;
  final int bytes;
  final String sha256;

  /// Null if the book is in the public domain.
  final String? licence;

  Uri get address =>
      Uri.https('github.com', '/Mansour-J/RookLab/releases/download/books-2026-12/$file');
}
