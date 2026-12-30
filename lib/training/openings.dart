import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/read_asset.dart';

/// An opening with a name.
final class Opening {
  const Opening({required this.eco, required this.name, required this.moves});

  /// The code of the Encyclopaedia of Chess Openings, such as `C50`.
  final String eco;

  final String name;

  /// In standard algebraic notation, separated by spaces.
  final String moves;

  /// The game up to the end of the opening.
  Game get game => gameOf(moves);

  static Game gameOf(String moves) {
    var game = Game();
    for (final san in moves.split(' ')) {
      game = game.play(game.position.parseSan(san) ?? (throw FormatException('Not legal', san)));
    }
    return game;
  }
}

/// What is known about a position: the name of the opening, if it has one, and the moves, those played
/// most often first.
typedef BookPosition = ({String? eco, String? name, List<PlayedMove> moves});

/// How openings are called, and what people played in them.
final class OpeningBook {
  OpeningBook._(this._lines, this.openings);

  factory OpeningBook.parse({required String book, required String names}) {
    final lines = <String, String>{};
    for (final line in book.split('\n')) {
      final end = line.indexOf('|');
      if (end > 0) lines[line.substring(0, end)] = line;
    }
    return OpeningBook._(lines, [
      for (final line in names.split('\n'))
        if (line.split('\t') case [final eco, final name, final moves])
          Opening(eco: eco, name: name, moves: moves),
    ]);
  }

  /// The line of the file for each position. Most are never asked for, so they are taken apart later.
  final Map<String, String> _lines;

  /// All openings with a name, in the order of their codes. A name can be there more than once, with
  /// different moves.
  final List<Opening> openings;

  /// Null if the position is not in the book. How it was reached makes no difference.
  BookPosition? operator [](Position position) {
    final line = _lines[position.fen.split(' ').take(4).join(' ')];
    if (line == null) return null;
    final [_, name, moves] = line.split('|');
    return (
      eco: name.isEmpty ? null : name.substring(0, 3),
      name: name.isEmpty ? null : name.substring(4),
      moves: [
        for (final move in moves.split(','))
          if (move.split(' ') case [final san, final white, final draws, final black])
            (san: san, white: int.parse(white), draws: int.parse(draws), black: int.parse(black)),
      ],
    );
  }

  /// The names of the positions that have one, by the first four fields of their FEN.
  late final Map<String, String> namesByPosition = {
    for (final MapEntry(key: position, value: line) in _lines.entries)
      if (line.split('|')[1] case final name when name.isNotEmpty) position: name.substring(4),
  };

  /// The name of the opening that [game] is in: that of the last position that has one.
  ({String eco, String name})? nameOf(Game game) {
    for (final node in [...game.moves.reversed, game.start]) {
      if (this[node.position] case (:final eco?, :final name?, moves: _)) {
        return (eco: eco, name: name);
      }
    }
    return null;
  }

  /// The shortest way into the opening with this [name], which may be without that of a variation. Null if there is
  /// none.
  Opening? named(String name) {
    final found = [
      for (final opening in openings)
        if (opening.name == name || opening.name.startsWith('$name:')) opening,
    ];
    if (found.isEmpty) return null;
    final exact = found.where((it) => it.name == name);
    return (exact.isEmpty ? found : exact).reduce(
      (a, b) => b.moves.length < a.moves.length ? b : a,
    );
  }

  /// The openings whose name or code has all the words of [text], those with the shortest names first.
  List<Opening> search(String text) {
    final words = text.toLowerCase().split(RegExp(r'\s+')).where((it) => it.isNotEmpty).toList();
    return [
      for (final opening in openings)
        if ('${opening.eco} ${opening.name}'.toLowerCase() case final name
            when words.every(name.contains))
          opening,
    ]..sort((a, b) {
      final byLength = a.name.length.compareTo(b.name.length);
      return byLength != 0 ? byLength : a.moves.length.compareTo(b.moves.length);
    });
  }
}

final openingBookProvider = FutureProvider<OpeningBook>((ref) async {
  final (book, names) = await (
    readTrainingAsset('book.txt'),
    readTrainingAsset('openings.tsv'),
  ).wait;
  return OpeningBook.parse(book: book, names: names);
});

/// An opening that the user wants to know by heart, from one [side].
final class OpeningLine {
  const OpeningLine(this.side, this.moves);

  factory OpeningLine.parse(String text) {
    final space = text.indexOf(' ');
    return OpeningLine(Side.values.byName(text.substring(0, space)), text.substring(space + 1));
  }

  final Side side;

  /// In standard algebraic notation, separated by spaces.
  final String moves;

  /// Null if the user would have nothing to do in it.
  static OpeningLine? of(Game game, Side side) => game.moves.any((move) => move.side == side)
      ? OpeningLine(side, game.moves.map((move) => move.san).join(' '))
      : null;

  Exercise start() => Exercise(
    Chess.initial,
    line: Opening.gameOf(moves).moves.map((node) => node.move).toList(),
    side: side,
  );

  @override
  String toString() => '${side.name} $moves';

  @override
  bool operator ==(Object other) =>
      other is OpeningLine && other.side == side && other.moves == moves;

  @override
  int get hashCode => Object.hash(side, moves);
}
