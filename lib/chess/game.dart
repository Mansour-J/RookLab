import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game_status.dart';

/// A position in a game, and the moves that were played from it.
///
/// Nodes never change. A changed game has new nodes for the change and for what leads up to it, and
/// shares all the others with the game it was made from.
class GameNode {
  const GameNode({required this.position, this.comments = const [], this.children = const []});

  final Position position;

  /// What was written about this point in the game, as in PGN: with commands such as `[%clk 0:59]`.
  final List<String> comments;

  /// The moves that were played from here. The first continues the line, the others are variations.
  final List<MoveNode> children;

  /// This node with other comments.
  GameNode withComments(List<String> comments) =>
      GameNode(position: position, comments: List.unmodifiable(comments), children: children);

  /// This node with other moves after it.
  GameNode withChildren(List<MoveNode> children) =>
      GameNode(position: position, comments: comments, children: List.unmodifiable(children));
}

/// A move, and the position it led to.
final class MoveNode extends GameNode {
  const MoveNode({
    required this.move,
    required this.san,
    required super.position,
    this.startingComments = const [],
    super.comments,
    this.glyphs = const [],
    super.children,
  });

  /// The move as [Position.normalizeMove] returns it: castling moves the king onto the rook.
  final Move move;

  /// The move in standard algebraic notation, such as `Nf3+`.
  final String san;

  /// What was written before the move. PGN allows that at the start of a variation.
  final List<String> startingComments;

  /// Judgements on the move, such as "good move", by their number in PGN.
  final List<int> glyphs;

  /// How a side that passes is written. Only books have this: see `readBookGame`.
  static const nullMove = '--';

  bool get isNullMove => san == nullMove;

  /// The side that made the move.
  Side get side => position.turn.opposite;

  /// The number of the move, which White's move and Black's answer share.
  int get number => side == Side.white ? position.fullmoves : position.fullmoves - 1;

  /// The move with its number, such as `12. Nf3` for White or `12… Nf6` for Black.
  String get numbered => side == Side.white ? '$number. $san' : '$number… $san';

  /// The move as it is seen on the board, where a king that castles does not end up on the rook.
  Move get onBoard {
    if (!san.startsWith('O-O')) return move;
    final from = (move as NormalMove).from;
    final file = san.startsWith('O-O-O') ? File.c : File.g;
    return NormalMove(from: from, to: Square.fromCoords(file, from.rank));
  }

  @override
  MoveNode withComments(List<String> comments) => _copy(comments: comments);

  MoveNode withGlyphs(List<int> glyphs) => _copy(glyphs: glyphs);

  MoveNode _copy({List<String>? comments, List<int>? glyphs}) => MoveNode(
    move: move,
    san: san,
    position: position,
    startingComments: startingComments,
    comments: List.unmodifiable(comments ?? this.comments),
    glyphs: List.unmodifiable(glyphs ?? this.glyphs),
    children: children,
  );

  @override
  MoveNode withChildren(List<MoveNode> children) => MoveNode(
    move: move,
    san: san,
    position: position,
    startingComments: startingComments,
    comments: comments,
    glyphs: glyphs,
    children: List.unmodifiable(children),
  );
}

/// A game with its variations, opened at one of its positions.
///
/// Games never change either. Every method that seems to change one returns another.
final class Game {
  /// A game without moves.
  Game([Position start = Chess.initial]) : this.from(GameNode(position: start));

  /// The game that begins with [start], opened there.
  Game.from(GameNode start, {Map<String, String> tags = const {}})
    : this._(start, const [], Map.unmodifiable(tags));

  Game._(this.start, List<MoveNode> moves, this.tags) : moves = List.unmodifiable(moves);

  /// Facts about the game, such as the names of the players, by their name in PGN.
  final Map<String, String> tags;

  final GameNode start;

  /// The moves from [start] to the position at which the game is opened.
  final List<MoveNode> moves;

  /// The point at which the game is opened.
  GameNode get current => moves.lastOrNull ?? start;

  Position get position => current.position;

  bool get isAtStart => moves.isEmpty;

  /// Whether the current line goes no further.
  bool get isAtEnd => current.children.isEmpty;

  /// The status at [position].
  late final GameStatus status = GameStatus.of([
    start.position,
    for (final move in moves) move.position,
  ]);

  /// How the game ended, as PGN has it: `1-0`, `0-1`, `1/2-1/2`, or `*` if it did not or if it is not
  /// known.
  ///
  /// This is what the board says at the end of the main line. A game can also end in a way that the
  /// board does not show, such as when a player resigns, and then the tags tell.
  late final String result = Outcome.toPgnString(switch (toStart().toEnd().status) {
    GameOver(:final winner) => Outcome(winner: winner),
    GameOngoing() => Outcome.fromPgn(tags['Result']),
  });

  /// Continues from the current position with [move].
  ///
  /// If that was played before, this only goes there. Otherwise it is added, as a variation if there
  /// was another move already.
  ///
  /// Throws a [PlayException] if the move is illegal. A game whose [status] is [GameOver] can still be
  /// continued if there are legal moves, as after a fivefold repetition: whether to allow that is up
  /// to the caller.
  Game play(Move move) {
    // dartchess accepts a pawn move to the last rank that does not say what to promote to, and
    // would leave the pawn standing there.
    if (move case NormalMove(:final from, :final to, promotion: null)
        when position.board.pawns.has(from) && SquareSet.backranks.has(to)) {
      throw PlayException('${move.uci} must name a promotion piece, in position ${position.fen}');
    }

    final normalized = position.normalizeMove(move);
    for (final child in current.children) {
      if (child.move == normalized) return _step(child);
    }
    final (next, san) = position.makeSan(normalized);
    final child = MoveNode(move: normalized, san: san, position: next);
    return _withChildren([...current.children, child])._step(child);
  }

  Game back() => isAtStart ? this : _openedAt(moves.sublist(0, moves.length - 1));

  /// Goes to the next move of the current line.
  Game forward() => isAtEnd ? this : _step(current.children.first);

  /// Goes to the next of the moves that were played in the same position as the last move, if any.
  Game nextVariation() => _toSibling(1);

  /// Goes to the previous of the moves that were played in the same position as the last move, if any.
  Game previousVariation() => _toSibling(-1);

  Game toStart() => _openedAt(const []);

  /// Goes to the end of the current line, which can be a variation.
  Game toEnd() => _openedAt([...moves, ..._lineFrom(current)]);

  /// Opens the game at [node], which must be part of it.
  Game goTo(GameNode node) {
    final path = _pathTo(node, start);
    if (path == null) throw ArgumentError.value(node, 'node', 'not in this game');
    return _openedAt(path);
  }

  /// Where the game is opened, in a form that can be written down: for each of the [moves], its index
  /// among the moves that were played in that position.
  List<int> get path {
    final path = <int>[];
    var node = start;
    for (final move in moves) {
      path.add(node.children.indexWhere((child) => identical(child, move)));
      node = move;
    }
    return path;
  }

  /// Opens the game at the end of a [path], or as far along it as there are moves.
  Game goAlong(Iterable<int> path) {
    final moves = <MoveNode>[];
    var node = start;
    for (final index in path) {
      if (index < 0 || index >= node.children.length) break;
      moves.add(node = node.children[index]);
    }
    return _openedAt(moves);
  }

  /// Removes the last move and all that followed it, and goes back to the position before it.
  Game delete() {
    if (isAtStart) return this;
    final parent = back();
    return parent._withChildren([
      for (final child in parent.current.children)
        if (!identical(child, current)) child,
    ]);
  }

  /// Whether the moves up to here are how the game went, and not a variation on it.
  bool get isMainLine {
    var node = start;
    for (final move in moves) {
      if (!identical(node.children.first, move)) return false;
      node = move;
    }
    return true;
  }

  /// Turns the moves up to here into the main line. What was the main line becomes a variation.
  Game makeMainLine() {
    var game = toStart();
    for (final move in moves) {
      if (!identical(game.current.children.first, move)) {
        game = game._withChildren([
          move,
          for (final other in game.current.children)
            if (!identical(other, move)) other,
        ]);
      }
      game = game._step(move);
    }
    return game;
  }

  Game _openedAt(List<MoveNode> moves) => Game._(start, moves, tags);

  Game _toSibling(int offset) {
    if (isAtStart) return this;
    final parent = back();
    final siblings = parent.current.children;
    final index = siblings.indexWhere((sibling) => identical(sibling, current)) + offset;
    return index < 0 || index >= siblings.length ? this : parent._step(siblings[index]);
  }

  Game _step(MoveNode child) => _openedAt([...moves, child]);

  /// This game with other [comments] at the current position and other [glyphs] on the move that led
  /// there.
  Game annotate({List<String>? comments, List<int>? glyphs}) {
    var node = current;
    if (comments != null) node = node.withComments(comments);
    if (glyphs != null && node is MoveNode) node = node.withGlyphs(glyphs);
    return identical(node, current) ? this : _withCurrent(node);
  }

  /// This game with other moves after the current position.
  Game _withChildren(List<MoveNode> children) => _withCurrent(current.withChildren(children));

  /// This game with [node] in place of the one at which it is opened.
  Game _withCurrent(GameNode node) {
    if (isAtStart) return Game._(node, const [], tags);

    var changed = node as MoveNode;
    final path = [changed];
    for (var i = moves.length - 1; i > 0; i--) {
      changed = moves[i - 1].withChildren(_replace(moves[i - 1].children, moves[i], changed));
      path.add(changed);
    }
    return Game._(
      start.withChildren(_replace(start.children, moves.first, changed)),
      path.reversed.toList(),
      tags,
    );
  }
}

List<MoveNode> _replace(List<MoveNode> nodes, MoveNode old, MoveNode replacement) => [
  for (final node in nodes) identical(node, old) ? replacement : node,
];

/// The moves after [node] that continue its line.
Iterable<MoveNode> _lineFrom(GameNode node) sync* {
  while (node.children.isNotEmpty) {
    yield node = node.children.first;
  }
}

/// The moves from [from] to [target], or null if it cannot be reached from there.
List<MoveNode>? _pathTo(GameNode target, GameNode from) {
  if (identical(target, from)) return const [];
  // Only a variation needs a recursive call. A line can be hundreds of moves long.
  final path = <MoveNode>[];
  var node = from;
  while (node.children.isNotEmpty) {
    for (final variation in node.children.skip(1)) {
      if (_pathTo(target, variation) case final rest?) return [...path, variation, ...rest];
    }
    path.add(node.children.first);
    node = path.last;
    if (identical(target, node)) return path;
  }
  return null;
}
