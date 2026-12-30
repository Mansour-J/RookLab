import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/openings.dart';

/// A name for a position that is the same however it was reached: the first four fields of its FEN.
String positionName(Position position) => position.fen.split(' ').take(4).join(' ');

/// What somebody wants to play with one [side], as a game with variations.
final class Repertoire {
  Repertoire(this.side, this.game);

  /// What somebody plays already, going by [movesIn], which has the moves of their games in a position, those played
  /// most often first. Of their own moves only the first counts, and of the others all that came up at least
  /// [fewest] times.
  factory Repertoire.ofPlayed(
    Side side,
    List<PlayedMove> Function(Position position) movesIn, {
    int fewest = 3,
  }) {
    final seen = <String>{};
    List<MoveNode> childrenOf(Position position, int ply) {
      // A position that is reached in another way needs its answer only once.
      if (ply == _deepestPlayed || !seen.add(positionName(position))) return const [];
      final moves = movesIn(position).where((move) => move.games >= fewest);
      return [
        for (final played in position.turn == side ? moves.take(1) : moves)
          if (Game(position).play(position.parseSan(played.san)!).moves.single case final node)
            node.withChildren(childrenOf(node.position, ply + 1)),
      ];
    }

    return Repertoire(side, Game.from(Game().start.withChildren(childrenOf(Chess.initial, 0))));
  }

  /// Twelve moves of each side. Later ones say more about the game than about the opening.
  static const _deepestPlayed = 24;

  final Side side;
  final Game game;

  /// The moves of [side] for each position in which it has one, the preferred one first. A position that is
  /// reached in two ways needs an answer only once.
  late final Map<String, List<MoveNode>> _answers = _findAnswers();

  List<MoveNode> answersTo(Position position) => _answers[positionName(position)] ?? const [];

  /// How many of [moves], which begin where the repertoire does, are not in it yet.
  int countNew(List<MoveNode> moves) {
    GameNode node = game.start;
    for (final (index, move) in moves.indexed) {
      final known = node.children.where((child) => child.move == move.move).firstOrNull;
      if (known == null) return moves.length - index;
      node = known;
    }
    return 0;
  }

  /// This with [moves] added to it.
  Repertoire withMoves(List<MoveNode> moves) {
    var game = this.game.toStart();
    for (final move in moves) {
      game = game.play(move.move);
    }
    return Repertoire(side, game.toStart());
  }

  /// This with all lines of another [game], which has to begin where this does.
  Repertoire withGame(Game game) {
    List<MoveNode> join(List<MoveNode> ours, List<MoveNode> theirs) => [
      for (final node in ours)
        if (theirs.where((it) => it.move == node.move).firstOrNull case final same?)
          node.withChildren(join(node.children, same.children))
        else
          node,
      for (final node in theirs)
        if (ours.every((it) => it.move != node.move)) node,
    ];

    final start = this.game.start;
    return Repertoire(
      side,
      Game.from(
        start.withChildren(join(start.children, game.start.children)),
        tags: this.game.tags,
      ),
    );
  }

  /// In what part of the games [moves] are played, if this side plays them as it wants to. Only the moves of the
  /// other side have a probability, as in [Coverage].
  double reachOf(List<MoveNode> moves, OpeningBook book) {
    var reach = 1.0;
    var position = game.start.position;
    for (final move in moves) {
      if (position.turn != side) {
        reach *=
            Coverage.repliesIn(
              book,
              position,
            ).where((it) => it.move.san == move.san).firstOrNull?.share ??
            0;
      }
      position = move.position;
    }
    return reach;
  }

  /// This without [move] in [position], and without all that follows it, wherever that position is reached.
  Repertoire without(Position position, Move move) {
    final name = positionName(position);
    List<MoveNode> childrenOf(GameNode node) {
      final isThere = positionName(node.position) == name;
      return [
        for (final child in node.children)
          if (!isThere || child.move != move) child.withChildren(childrenOf(child)),
      ];
    }

    return Repertoire(
      side,
      Game.from(game.start.withChildren(childrenOf(game.start)), tags: game.tags),
    );
  }

  /// The positions that can be trained, those with the fewest moves before them first.
  late final List<RepertoirePosition> positions = _findPositions();

  List<RepertoirePosition> _findPositions() {
    final positions = <String, RepertoirePosition>{};
    var level = <(GameNode?, GameNode)>[(null, game.start)];
    while (level.isNotEmpty) {
      for (final (before, node) in level) {
        final name = positionName(node.position);
        final answers = _answers[name];
        if (node.position.turn != side || answers == null) continue;
        positions.putIfAbsent(name, () => RepertoirePosition._(side, name, before, node, answers));
      }
      level = [
        for (final (_, node) in level)
          for (final child in node.children) (node, child),
      ];
    }
    return List.unmodifiable(positions.values);
  }

  /// Every line from the first move to the last one of [side], as an exercise.
  late final List<Exercise> lines = _findLines();

  List<Exercise> _findLines() {
    final lines = <Exercise>[];
    final unread = <(GameNode, List<MoveNode>)>[(game.start, const [])];
    while (unread.isNotEmpty) {
      final (node, moves) = unread.removeLast();
      if (node.children.isEmpty) {
        // A move of the other side at the end asks for nothing.
        final end = moves.lastIndexWhere((move) => move.side == side) + 1;
        if (end > 0) {
          lines.add(
            Exercise(
              game.start.position,
              line: [for (final move in moves.take(end)) move.move],
              side: side,
            ),
          );
        }
      }
      for (final child in node.children.reversed) {
        unread.add((child, [...moves, child]));
      }
    }
    return List.unmodifiable(lines);
  }

  Map<String, List<MoveNode>> _findAnswers() {
    final answers = <String, List<MoveNode>>{};
    final unread = <GameNode>[game.start];
    while (unread.isNotEmpty) {
      final node = unread.removeLast();
      if (node.position.turn == side && node.children.isNotEmpty) {
        final known = answers.putIfAbsent(positionName(node.position), () => []);
        for (final child in node.children) {
          if (known.every((other) => other.move != child.move)) known.add(child);
        }
      }
      // The first is read next, so that the main line decides what comes first.
      unread.addAll(node.children.reversed);
    }
    return answers;
  }
}

/// A position in which the user has to know what to play.
final class RepertoirePosition {
  const RepertoirePosition._(this.side, this.name, this._before, this._node, this._answers);

  final Side side;

  /// See [positionName].
  final String name;

  /// The position before the last move of the other side, if there was one.
  final GameNode? _before;
  final GameNode _node;
  final List<MoveNode> _answers;

  /// How the training calls it. It hangs on the position alone, so that what the user knows stays known when the
  /// repertoire gets other moves around it.
  String get item => '${side.name} $name';

  /// The other side moves first, so that the user sees what they answer. Each answer in the repertoire is right.
  Exercise start() {
    final node = _node;
    final last = node is MoveNode ? node : null;
    final others = {for (final answer in _answers.skip(1)) answer.move};
    return Exercise(
      last == null ? node.position : _before!.position,
      line: [?last?.move, _answers.first.move],
      side: side,
      alternatives: {if (others.isNotEmpty) (last == null ? 0 : 1): others},
    );
  }
}

/// A position that will be reached, and to which a repertoire has no answer.
typedef Gap = ({
  Position position,

  /// The likeliest way there, in standard algebraic notation.
  List<String> moves,

  /// In what part of the games it is reached.
  double reach,
});

/// How well a repertoire is prepared for what people play.
final class Coverage {
  const Coverage._({required this.covered, required this.gaps});

  /// Follows [repertoire] and the moves that people play against it in [book].
  ///
  /// Only the moves of the other side have a probability. If the repertoire has more than one answer, each is
  /// played as often as the others. A line is followed until it comes up less than once in [oneIn] games, or
  /// until the book ends.
  ///
  /// It begins at the start of the repertoire, or at [from], which is reached in the part [reach] of the games.
  factory Coverage.of(
    Repertoire repertoire,
    OpeningBook book, {
    required int oneIn,
    Position? from,
    double reach = 1,
  }) {
    final gaps = <String, _Place>{};
    final start = from ?? repertoire.game.start.position;
    var level = {positionName(start): _Place(start, reach, reach, null)};
    // Moves can lead in circles, and then only this ends it.
    for (var ply = 0; ply < _deepest && level.isNotEmpty; ply++) {
      final next = <String, _Place>{};
      for (final MapEntry(key: name, value: place) in level.entries) {
        if (place.reach * oneIn < 1) continue;
        final position = place.position;
        if (position.isGameOver) continue;
        if (position.turn == repertoire.side) {
          final answers = repertoire.answersTo(position);
          if (answers.isEmpty) gaps.add(name, place);
          for (final answer in answers) {
            next.add(
              positionName(answer.position),
              _Place.after(place, answer.position, answer.san, 1 / answers.length),
            );
          }
        } else {
          for (final (:move, :share) in repliesIn(book, position)) {
            final san = move.san;
            final after = position.playUnchecked(position.parseSan(san)!);
            next.add(positionName(after), _Place.after(place, after, san, share));
          }
        }
      }
      level = next;
    }

    final missing = gaps.values.fold<double>(0, (sum, gap) => sum + gap.reach);
    return Coverage._(
      covered: reach == 0 ? 1 : (1 - missing / reach).clamp(0, 1),
      gaps: List.unmodifiable(
        <Gap>[
          for (final gap in gaps.values)
            (position: gap.position, moves: gap.moves, reach: gap.reach),
        ]..sort((a, b) => b.reach.compareTo(a.reach)),
      ),
    );
  }

  /// Far beyond any book.
  static const _deepest = 60;

  /// The part of the games for which there is an answer to everything, from 0 to 1.
  final double covered;

  /// The same in per cent. Only when nothing is missing is it 100, and only without any answer 0.
  int get percent => gaps.isEmpty
      ? 100
      : covered < 1e-9
      ? 0
      : (covered * 100).round().clamp(1, 99);

  /// Where an answer is missing, the likeliest first.
  final List<Gap> gaps;

  /// The moves that people play in [position], with the part of the games in which they do.
  static List<({PlayedMove move, double share})> repliesIn(OpeningBook book, Position position) {
    final moves = book[position]?.moves ?? const <PlayedMove>[];
    final games = moves.fold<int>(0, (sum, move) => sum + move.games);
    if (games == 0) return const [];
    return [for (final move in moves) (move: move, share: move.games / games)];
  }
}

/// A position on the way through a repertoire.
final class _Place {
  _Place(this.position, this.reach, this.likeliest, this.last);

  _Place.after(_Place before, Position position, String san, double share)
    : this(position, before.reach * share, before.reach * share, (before: before, san: san));

  final Position position;

  /// In what part of the games it is reached, in all ways together.
  final double reach;

  /// The same for the likeliest way alone, which [last] belongs to.
  final double likeliest;

  final ({_Place before, String san})? last;

  List<String> get moves {
    final moves = <String>[];
    for (var step = last; step != null; step = step.before.last) {
      moves.add(step.san);
    }
    return moves.reversed.toList();
  }

  _Place joinedWith(_Place other) {
    final best = other.likeliest > likeliest ? other : this;
    return _Place(position, reach + other.reach, best.likeliest, best.last);
  }
}

extension on Map<String, _Place> {
  void add(String name, _Place place) =>
      update(name, (known) => known.joinedWith(place), ifAbsent: () => place);
}

/// Where a game went on without a repertoire.
final class Departure {
  const Departure._({required this.move, required this.ply, required this.expected});

  /// Follows the main line of [game], which this side of the [repertoire] has played. Null if the game never was in
  /// it, or ended while it still was.
  static Departure? of(Game game, Repertoire repertoire) {
    var node = game.start;
    var isKnown = false;
    for (var ply = 1; node.children.isNotEmpty; ply++) {
      final next = node.children.first;
      if (node.position.turn == repertoire.side) {
        final answers = repertoire.answersTo(node.position);
        if (answers.isEmpty) {
          return isKnown && node is MoveNode
              ? Departure._(move: node, ply: ply - 1, expected: null)
              : null;
        }
        if (answers.every((answer) => answer.move != next.move)) {
          return Departure._(move: next, ply: ply, expected: answers.first);
        }
        isKnown = true;
      }
      node = next;
    }
    return null;
  }

  /// The move with which the game left it.
  final MoveNode move;

  /// How many moves of either side the game had after it.
  final int ply;

  /// What the repertoire has instead. Null if the [move] is of the other side, and there is no answer to it.
  final MoveNode? expected;
}
