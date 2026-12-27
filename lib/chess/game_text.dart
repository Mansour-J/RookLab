import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/move_text.dart';
import 'package:rooklab/chess/piece_letters.dart';

/// A game that was read from a text, and what was left out.
final class GameReading {
  const GameReading(
    this.game, {
    this.gamesInText = 1,
    this.firstIllegalMove,
    this.shortenedVariations = 0,
  });

  final Game game;

  /// How many games the text holds. Only the first is read.
  final int gamesInText;

  /// The move of the main line, with its number, before which the game had to stop.
  final String? firstIllegalMove;

  /// How many variations stop early or are missing, because of an illegal move. Some programs write
  /// null moves in them, which are not chess moves.
  final int shortenedVariations;
}

/// Why no game could be read from a text.
sealed class GameTextException implements Exception {
  const GameTextException();
}

/// There is no position and no move in the text.
final class NoGameInText extends GameTextException {
  const NoGameInText();
}

/// The game follows other rules.
final class UnsupportedVariant extends GameTextException {
  const UnsupportedVariant(this.name);

  final String name;
}

/// The text has [word] where a move could be, such as the German `Sf3`.
///
/// Without this check that would be read as `f3`, which may well be legal too.
final class UnknownNotation extends GameTextException {
  const UnknownNotation(this.word);

  final String word;
}

/// The position is written in a wrong way, or cannot occur in chess.
final class InvalidPosition extends GameTextException {
  const InvalidPosition(this.problem);

  final PositionProblem problem;
}

enum PositionProblem {
  /// There is more or less than a FEN should have.
  format,

  /// The rows do not add up to 8 by 8 squares.
  board,
  sideToMove,
  castlingRights,
  enPassantSquare,
  moveCounters,

  /// A side has no king, or more than one.
  kings,

  /// The side to move could take the king.
  oppositeCheck,
  pawnsOnLastRank,
}

/// Reads a position in FEN or a game in PGN, whichever [text] holds.
///
/// Throws a [GameTextException] if there is nothing to show. A game with an illegal move is read up to
/// that move.
GameReading readGame(String text) {
  if (_fenStart.hasMatch(text)) return GameReading(Game(_position(fen: text.trim())));

  final games = _splitGames(text);
  return _readPgn(games.first, gamesInText: games.length);
}

/// Reads all games in a PGN file, one at a time, so that a caller can do other things in between.
///
/// Each is either a game, or the reason why it could not be read.
Iterable<({GameReading? reading, GameTextException? problem})> readGames(String text) sync* {
  final games = _splitGames(text);
  for (final game in games) {
    try {
      yield (reading: _readPgn(game, gamesInText: games.length), problem: null);
    } on GameTextException catch (problem) {
      yield (reading: null, problem: problem);
    }
  }
}

/// Reads one game of a book, from a text as `splitPgn` returns it.
///
/// Books are more colourful than games. Their authors pass a move to show a threat, and name the pieces in
/// their own language. Both is understood here. Everywhere else a null move would be a surprise: it is not
/// a chess move, and an engine does not know it.
GameReading readBookGame(String pgn) {
  final parts = _splitGames(pgn).first;
  try {
    return _readPgn(parts, gamesInText: 1, hasNullMoves: true);
  } on UnknownNotation {
    GameReading? best;
    var most = 0;
    for (final letters in PieceLetters.values) {
      final moves = StringBuffer(
        '${parts.moves}'.splitMapJoin(_notMoves, onNonMatch: letters.toEnglish),
      );
      try {
        final reading = _readPgn(
          (tags: parts.tags, moves: moves),
          gamesInText: 1,
          hasNullMoves: true,
        );
        if (reading.firstIllegalMove == null && reading.shortenedVariations == 0) return reading;
        final length = reading.game.toEnd().moves.length;
        if (length > most) (best, most) = (reading, length);
      } on UnknownNotation {
        continue;
      }
    }
    if (best == null) rethrow;
    return best;
  }
}

typedef _PgnParts = ({Map<String, String> tags, StringBuffer moves});

GameReading _readPgn(_PgnParts parts, {required int gamesInText, bool hasNullMoves = false}) {
  final (:tags, :moves) = parts;
  final pgn = PgnGame.parsePgn(_checkNotation('$moves'), initHeaders: PgnGame.emptyHeaders);
  if (tags.isEmpty && pgn.moves.children.isEmpty) throw const NoGameInText();

  final variant = tags['Variant'];
  if (Rule.fromPgn(variant) != Rule.chess) throw UnsupportedVariant(variant!);

  final tree = _TreeReader(hasNullMoves: hasNullMoves);
  final position = _position(fen: tags['FEN']);
  final start = GameNode(
    position: position,
    comments: pgn.comments,
    children: tree.read(pgn.moves, position),
  );
  return GameReading(
    Game.from(
      start,
      tags: {
        for (final MapEntry(key: name, :value) in {
          ...tags,
          'Result': ?_result.firstMatch('$moves')?[1],
        }.entries)
          // The position is in the game itself, and the others are ways to say that nothing is known.
          if (!const {'FEN', 'SetUp'}.contains(name) && value != PgnGame.defaultHeaders()[name])
            name: value,
      },
    ),
    gamesInText: gamesInText,
    firstIllegalMove: tree.firstIllegalMove,
    shortenedVariations: tree.shortenedVariations,
  );
}

/// Writes [game] in PGN, with all variations and comments.
///
/// [readGame] makes the same game of it, opened at the start.
String writePgn(Game game) {
  final start = game.start.position;
  final pgn = PgnGame(
    headers: {
      ...PgnGame.defaultHeaders(),
      ...game.tags,
      'Result': game.result,
      if (start != Chess.initial) ...{
        'SetUp': '1',
        'FEN': start.fen,
        if (start.castlesAsInChess960) 'Variant': 'Chess960',
      },
    },
    moves: PgnNode(),
    comments: game.start.comments,
  );

  final unfinished = <(GameNode, PgnNode)>[(game.start, pgn.moves)];
  while (unfinished.isNotEmpty) {
    final (from, to) = unfinished.removeLast();
    for (final child in from.children) {
      final written = PgnChildNode(
        PgnNodeData(
          san: child.san,
          // An empty list makes dartchess repeat the number of the move.
          startingComments: child.startingComments.isEmpty ? null : child.startingComments,
          comments: child.comments,
          nags: child.glyphs.isEmpty ? null : child.glyphs,
        ),
      );
      to.children.add(written);
      unfinished.add((child, written));
    }
  }
  return pgn.makePgn();
}

/// The first field of a FEN: rows of pieces and numbers, with slashes in between. There should be
/// eight, but a FEN that misses one is better reported than taken for something else.
final _fenStart = RegExp(r'^\s*([\dpnbrqk]+(?:/[\dpnbrqk]*){5,})(?:[\s_]|$)', caseSensitive: false);

Position _position({String? fen}) {
  if (fen == null || fen.trim().isEmpty) return Chess.initial;

  // dartchess relies on this. With a row too many it puts pieces next to the board.
  final rows = _fenStart.firstMatch(fen)?[1]?.split('/') ?? const [];
  if (rows.length != 8 || rows.any((row) => _lengthOf(row) != 8)) {
    throw const InvalidPosition(PositionProblem.board);
  }

  try {
    // A check that no legal move can give is fine: composed positions have them, and the rules still
    // say what to do.
    return Chess.fromSetup(Setup.parseFen(fen), ignoreImpossibleCheck: true);
  } on FenException catch (exception) {
    throw InvalidPosition(switch (exception.cause) {
      IllegalFenCause.board => PositionProblem.board,
      IllegalFenCause.turn => PositionProblem.sideToMove,
      IllegalFenCause.castling => PositionProblem.castlingRights,
      IllegalFenCause.enPassant => PositionProblem.enPassantSquare,
      IllegalFenCause.halfmoveClock ||
      IllegalFenCause.fullmoveNumber => PositionProblem.moveCounters,
      IllegalFenCause.format ||
      IllegalFenCause.pockets ||
      IllegalFenCause.remainingChecks => PositionProblem.format,
    });
  } on PositionSetupException catch (exception) {
    throw InvalidPosition(switch (exception.cause) {
      IllegalSetupCause.oppositeCheck => PositionProblem.oppositeCheck,
      IllegalSetupCause.pawnsOnBackrank => PositionProblem.pawnsOnLastRank,
      IllegalSetupCause.empty || IllegalSetupCause.kings => PositionProblem.kings,
      IllegalSetupCause.impossibleCheck || IllegalSetupCause.variant => throw StateError(
        'Not checked for ordinary chess: ${exception.cause}',
      ),
    });
  }
}

/// How many squares a row of a FEN describes.
int _lengthOf(String row) =>
    row.split('').fold(0, (length, character) => length + (int.tryParse(character) ?? 1));

/// The result behind the moves. dartchess does not see it if it is a draw.
final _result = RegExp(r'(1-0|0-1|1/2-1/2)\s*$');

/// What a PGN file has besides moves: a tag, a comment in braces or up to the end of the line, or a
/// line that is meant for another program.
final _notMoves = RegExp(
  r'\[([A-Za-z0-9][\w+#=:-]*)\s+"((?:[^"\\\n]|\\.)*)"\s*\]|\{[^}]*\}?|;([^\n]*)|^%[^\n]*',
  multiLine: true,
);

/// Splits a PGN file into games, and takes their tags apart.
///
/// dartchess can do this too, but it takes an indented line that starts with `[%clk` for the start of a
/// new game, and a tag with a stray backslash for moves.
List<_PgnParts> _splitGames(String text) {
  final games = [(tags: <String, String>{}, moves: StringBuffer())];
  text.splitMapJoin(
    _notMoves,
    onMatch: (match) {
      if (match[1] case final name?) {
        // A tag after moves is the first of the next game.
        if (games.last.moves.isNotEmpty) {
          games.add((tags: <String, String>{}, moves: StringBuffer()));
        }
        games.last.tags[name] = match[2]!.replaceAllMapped(
          RegExp(r'\\(["\\])'),
          (escaped) => escaped[1]!,
        );
      } else if (match[3] case final comment?) {
        games.last.moves.write('{ ${comment.replaceAll('}', '').trim()} }');
      } else if (match[0]!.startsWith('{')) {
        games.last.moves.write(match[0]);
      }
      return '';
    },
    onNonMatch: (moves) {
      if (moves.trim().isNotEmpty) games.last.moves.write(moves);
      return '';
    },
  );
  return games;
}

const _figurines = {
  ...{'♔': 'K', '♕': 'Q', '♖': 'R', '♗': 'B', '♘': 'N', '♙': ''},
  ...{'♚': 'K', '♛': 'Q', '♜': 'R', '♝': 'B', '♞': 'N', '♟': ''},
};

final _figurine = RegExp('[${_figurines.keys.join()}]');
final _wordWithSquare = RegExp(r'[\p{L}\d:-]*[a-h][1-8]', unicode: true);
final _move = RegExp(r'^[KQRBN]?[a-h]?[1-8]?[x-]?[a-h][1-8]$');

/// The moves of a PGN with letters for the pieces, checked for moves that dartchess would misread.
///
/// It skips what it does not know, so it would find the moves `f3` in `♘f3` and in the German `Sf3`.
String _checkNotation(String moves) => moves.splitMapJoin(
  _notMoves,
  onNonMatch: (moves) {
    final text = moves.replaceAllMapped(_figurine, (figurine) => _figurines[figurine[0]]!);
    for (final word in _wordWithSquare.allMatches(text)) {
      if (!_move.hasMatch(word[0]!)) throw UnknownNotation(word[0]!);
    }
    return text;
  },
);

/// Turns the moves of a PGN, which dartchess has only split into words, into moves that are legal.
class _TreeReader {
  _TreeReader({required this.hasNullMoves});

  /// Whether a side may pass.
  final bool hasNullMoves;

  String? firstIllegalMove;
  int shortenedVariations = 0;

  /// Nobody nests variations this deep, but a damaged file can look like it.
  static const _maxDepth = 100;

  /// The moves after [node], at which [position] is on the board.
  List<MoveNode> read(PgnNode<PgnNodeData> node, Position position, {int depth = 0}) {
    // A line can be hundreds of moves long, so follow it in a loop. Only variations are recursive.
    final line = <({MoveNode move, List<MoveNode> variations})>[];
    while (node.children.isNotEmpty) {
      final [next, ...variations] = node.children;
      final move = _readMove(next.data, position);
      if (move == null) {
        if (depth == 0) {
          firstIllegalMove =
              '${position.fullmoves}${position.turn == Side.white ? '.' : '…'} ${next.data.san}';
        } else {
          shortenedVariations++;
        }
        break;
      }
      line.add((
        move: move,
        variations: [
          for (final variation in variations)
            ?_readVariation(variation, position, depth: depth + 1),
        ],
      ));
      node = next;
      position = move.position;
    }

    var children = const <MoveNode>[];
    for (final (:move, :variations) in line.reversed) {
      children = List.unmodifiable([move.withChildren(children), ...variations]);
    }
    return children;
  }

  MoveNode? _readVariation(
    PgnChildNode<PgnNodeData> node,
    Position position, {
    required int depth,
  }) {
    final move = depth <= _maxDepth ? _readMove(node.data, position) : null;
    if (move == null) {
      shortenedVariations++;
      return null;
    }
    return move.withChildren(read(node, move.position, depth: depth));
  }

  MoveNode? _readMove(PgnNodeData data, Position position) {
    if (hasNullMoves && data.san == MoveNode.nullMove) return _readNullMove(data, position);
    // More than one move means that the text leaves open which is meant.
    if (readMove(data.san, position) case [final move]) {
      // It is known to be legal.
      final (next, san) = position.makeSanUnchecked(move);
      return MoveNode(
        move: move,
        san: san,
        position: next,
        startingComments: data.startingComments ?? const [],
        comments: data.comments ?? const [],
        glyphs: data.nags ?? const [],
      );
    }
    return null;
  }

  /// Whoever is in check cannot pass.
  MoveNode? _readNullMove(PgnNodeData data, Position position) {
    final king = position.board.kingOf(position.turn);
    if (king == null || position.isCheck) return null;
    return MoveNode(
      move: NormalMove(from: king, to: king),
      san: MoveNode.nullMove,
      position: position.copyWith(
        turn: position.turn.opposite,
        epSquare: null,
        halfmoves: position.halfmoves + 1,
        fullmoves: position.fullmoves + (position.turn == Side.black ? 1 : 0),
      ),
      startingComments: data.startingComments ?? const [],
      comments: data.comments ?? const [],
      glyphs: data.nags ?? const [],
    );
  }
}
