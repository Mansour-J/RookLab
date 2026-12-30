import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/training/openings.dart';

/// A name for a position that is the same however it was reached: the first four fields of its FEN.
String positionName(Position position) => position.fen.split(' ').take(4).join(' ');

/// What somebody wants to play with one [side], as a game with variations.
final class Repertoire {
  Repertoire(this.side, this.game);

  final Side side;
  final Game game;

  /// The moves of [side] for each position in which it has one, the preferred one first. A position that is
  /// reached in two ways needs an answer only once.
  late final Map<String, List<MoveNode>> _answers = _findAnswers();

  List<MoveNode> answersTo(Position position) => _answers[positionName(position)] ?? const [];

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
