import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/network.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/scanner/pixels.dart';
import 'package:rooklab/scanner/understand.dart';

/// Finds the boards in a picture, and reads what is on them.
///
/// Three small networks do that, one after the other. The first sees the whole picture, made small, and says about where
/// boards are. The second sees one of them, and says where exactly its corners are. The third sees the board as if from
/// straight above, and says what is on its squares.
final class Eyes {
  Eyes._(this._find, this._straighten, this._read);

  /// Reads what `tool/scanner/export.py` has written.
  factory Eyes.read(ByteData data) {
    final weights = Weights(data);
    final eyes = Eyes._(FindNetwork(weights), StraightenNetwork(weights), ReadNetwork(weights));
    if (!weights.isEmpty) throw const FormatException('These are not the eyes that were expected');
    return eyes;
  }

  final FindNetwork _find;
  final StraightenNetwork _straighten;
  final ReadNetwork _read;

  /// The longest side of what the first network sees, and how many pixels it has for each of its places.
  static const _longest = 384;
  static const _place = 8;

  /// A page with more boards than this is none that a person reads.
  static const _mostBoards = 40;

  /// The boards in [picture], from the top to the bottom and from left to right.
  List<FoundBoard> look(Picture picture) {
    final pixels = Pixels(picture);
    final corners = <List<Offset>>[];
    final looks = <List<BoardScores>>[];
    for (final about in _findBoards(pixels)) {
      final seen = _readFrom(pixels, about) ?? _readFrom(pixels, _onItsCorner(about));
      if (seen == null || corners.any((it) => _isSame(it, seen.corners))) continue;
      final turned = _upright(pixels, seen.corners, seen.scores);
      corners.add(turned.corners);
      looks.add([turned.scores]);
    }
    for (final (index, squares) in understand(looks).indexed) {
      if (squares.any((it) => it.certainty < _sureEnough)) {
        looks[index].addAll(_lookAgain(pixels, corners[index]));
      }
    }
    return inReadingOrder([
      for (final (index, squares) in understand(looks).indexed)
        boardFrom(squares, looks[index], corners[index]),
    ]);
  }

  /// About where the corners of boards are, with the most certain one first.
  List<List<Offset>> _findBoards(Pixels pixels) {
    final scores = _find(pixels.whole(longest: _longest, multiple: 32));
    final scale = math.max(1, math.max(pixels.width, pixels.height) / _longest);
    final numbers = Float32List.sublistView(scores.numbers);
    final step = scores.depth * 4;
    double score(int x, int y) => x < 0 || y < 0 || x >= scores.width || y >= scores.height
        ? double.negativeInfinity
        : numbers[(y * scores.width + x) * step];

    final found = <({double score, List<Offset> corners})>[];
    for (var y = 0; y < scores.height; y++) {
      for (var x = 0; x < scores.width; x++) {
        final own = score(x, y);
        if (own < _leastFound) continue;
        // The middle of a board is where the score is higher than all around it.
        if ([
          for (var dy = -1; dy <= 1; dy++)
            for (var dx = -1; dx <= 1; dx++) score(x + dx, y + dy),
        ].any((it) => it > own)) {
          continue;
        }
        final start = (y * scores.width + x) * step + 1;
        final middle = Offset((x + 0.5) * _place, (y + 0.5) * _place);
        found.add((
          score: own,
          corners: [
            for (var i = 0; i < 8; i += 2)
              (middle + Offset(numbers[start + i], numbers[start + i + 1]) * 64) * scale.toDouble(),
          ],
        ));
      }
    }
    found.sort((a, b) => b.score.compareTo(a.score));
    final result = <List<Offset>>[];
    for (final (score: _, :corners) in found) {
      if (_isShape(corners) && !result.any((it) => _isSame(it, corners))) result.add(corners);
      if (result.length == _mostBoards) break;
    }
    return result;
  }

  /// Scores that are higher than this are worth a closer look. The last network still says no to some of them.
  static const _leastFound = -1.5;

  /// The same board, if the picture is on its side or upside down.
  ({List<Offset> corners, BoardScores scores}) _upright(
    Pixels pixels,
    List<Offset> corners,
    BoardScores scores,
  ) {
    final turns = _highest(scores.board, 1, 5) - 1;
    if (turns == 0) return (corners: corners, scores: scores);
    final upright = [for (var i = 0; i < 4; i++) corners[(i + turns) % 4]];
    return (corners: upright, scores: _read(pixels.straightened(upright, square: 32)));
  }

  /// A board on which every square is as sure as this is looked at only once.
  static const _sureEnough = 0.8;

  /// From where to look again: how much larger the board is there, and how far it moves, in squares.
  static const _otherPlaces = [(size: 1.02, x: 0.06, y: -0.05), (size: 0.98, x: -0.06, y: 0.05)];

  /// What looks different from a slightly different place is not sure, and the mean of several looks is better than each of
  /// them.
  Iterable<BoardScores> _lookAgain(Pixels pixels, List<Offset> corners) sync* {
    final view = View(corners);
    for (final (:size, :x, :y) in _otherPlaces) {
      yield _read(
        pixels.straightened([
          for (final (across, down) in _corners)
            view.at((across - 4) * size + 4 + x, (down - 4) * size + 4 + y),
        ], square: 32),
      );
    }
  }

  /// What is no board gets less than this from the last network. Boards get more than 7.
  static const _leastBoard = 5;

  /// What the last network says about the board that is about there. Null if there is none.
  ({List<Offset> corners, BoardScores scores})? _readFrom(Pixels pixels, List<Offset> about) {
    final corners = _correct(pixels, about);
    if (corners == null) return null;
    final scores = _read(pixels.straightened(corners, square: 32));
    return scores.board[5] > _leastBoard ? (corners: corners, scores: scores) : null;
  }

  /// Moves the corners to where they really are. Twice is nearly always enough, but not for a board that stands on its
  /// corner. Null if there can be no board.
  List<Offset>? _correct(Pixels pixels, List<Offset> about) {
    var corners = about;
    for (var times = 0; times < 4; times++) {
      final off = _straighten(pixels.straightened(corners, square: 16));
      final view = View(corners);
      corners = [
        for (final (index, (x, y)) in _corners.indexed)
          view.at(x + off[2 * index], y + off[2 * index + 1]),
      ];
      if (!_isShape(corners)) return null;
      final isClose = [for (var i = 0; i < 8; i += 2) Offset(off[i], off[i + 1])]
          .every((it) => it.distance < 0.1);
      if (times > 0 && isClose) break;
    }
    return corners;
  }

  /// The same place, turned by an eighth. A board that stands on its corner looks to the first network like a smaller one
  /// that does not.
  static List<Offset> _onItsCorner(List<Offset> corners) {
    final middle = _middle(corners);
    return [
      for (final Offset(:dx, :dy) in corners.map((it) => (it - middle) * (1.2 * math.sqrt1_2)))
        middle + Offset(dx - dy, dx + dy),
    ];
  }

  static const _corners = [(0.0, 0.0), (8.0, 0.0), (8.0, 8.0), (0.0, 8.0)];
}

/// Makes a board of what is on its [squares] from the top left of the picture, and of what the network said about the rest.
FoundBoard boardFrom(List<Understood> squares, List<BoardScores> looks, List<Offset> corners) {
  double sum(double Function(BoardScores) score) => looks.map(score).reduce((a, b) => a + b);
  final bottom = sum((it) => it.board[0]) > 0 ? Side.black : Side.white;
  final found = [
    for (final square in Square.values)
      if (bottom == Side.white ? square ^ 56 : square ^ 7 case final place)
        (
          piece: squares[place].piece,
          certainty: squares[place].certainty,
          isMarked: sum((it) => it.squares[place * 14 + 13]) > 0,
        ),
  ];
  return FoundBoard(corners: corners, squares: found, bottom: bottom, turn: turnFrom(found));
}

/// Whose turn it is if exactly two squares are marked, and a piece stands on one of them: it has just moved. Null if
/// that is not so, or if it cannot be right.
Side? turnFrom(List<FoundSquare> squares) {
  final marked = [
    for (final it in squares)
      if (it.isMarked) it.piece,
  ];
  if (marked.length != 2) return null;
  final [first, second] = marked;
  if ((first == null) == (second == null)) return null;
  final moved = (first ?? second)!.color;
  final board = [
    for (final (index, it) in squares.indexed)
      if (it.piece case final piece?) (Square(index), piece),
  ].fold(Board.empty, (board, it) => board.setPieceAt(it.$1, it.$2));
  final king = board.kingOf(moved);
  // Nobody may leave their own king in check.
  final isInCheck = king != null && board.attacksTo(king, moved.opposite).isNotEmpty;
  return isInCheck ? null : moved.opposite;
}

/// From the top to the bottom, and from left to right. Boards are beside each other if the middle of one is not above or
/// below the other.
List<FoundBoard> inReadingOrder(List<FoundBoard> boards) {
  final rest = [...boards]..sort((a, b) => _middle(a.corners).dy.compareTo(_middle(b.corners).dy));
  final result = <FoundBoard>[];
  while (rest.isNotEmpty) {
    final first = rest.first;
    final limit = _middle(first.corners).dy + _side(first.corners) / 2;
    final row = rest.where((it) => _middle(it.corners).dy < limit).toList()
      ..sort((a, b) => _middle(a.corners).dx.compareTo(_middle(b.corners).dx));
    result.addAll(row);
    rest.removeWhere(row.contains);
  }
  return result;
}

Offset _middle(List<Offset> corners) => corners.reduce((a, b) => a + b) / 4;

double _side(List<Offset> corners) =>
    [for (var i = 0; i < 4; i++) (corners[i] - corners[(i + 1) % 4]).distance]
        .reduce((a, b) => a + b) /
    4;

/// Whether two boards are at the same place: none can lie on top of another.
bool _isSame(List<Offset> a, List<Offset> b) =>
    (_middle(a) - _middle(b)).distance < 0.5 * math.max(_side(a), _side(b));

/// Whether these can be the corners of a board: clockwise, and not flat.
bool _isShape(List<Offset> corners) {
  final side = _side(corners);
  if (!side.isFinite || side < 16) return false;
  for (var i = 0; i < 4; i++) {
    final a = corners[(i + 1) % 4] - corners[i], b = corners[(i + 2) % 4] - corners[(i + 1) % 4];
    if (a.dx * b.dy - a.dy * b.dx < 0.15 * side * side) return false;
  }
  return true;
}

/// Where the highest of the numbers from [start] to before [end] is.
int _highest(Float32List numbers, int start, int end) {
  var best = start;
  for (var i = start + 1; i < end; i++) {
    if (numbers[i] > numbers[best]) best = i;
  }
  return best;
}
