import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/network.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/scanner/pixels.dart';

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
    final found = <FoundBoard>[];
    for (final corners in _findBoards(pixels)) {
      final board = _readBoard(pixels, corners);
      if (board != null && !found.any((it) => _isSame(it.corners, board.corners))) found.add(board);
    }
    return inReadingOrder(found);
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

  FoundBoard? _readBoard(Pixels pixels, List<Offset> about) {
    var corners = about;
    for (var i = 0; i < 2; i++) {
      final off = _straighten(pixels.straightened(corners, square: 16));
      final view = View(corners);
      corners = [
        for (final (index, (x, y)) in _corners.indexed)
          view.at(x + off[2 * index], y + off[2 * index + 1]),
      ];
      if (!_isShape(corners)) return null;
    }
    var scores = _read(pixels.straightened(corners, square: 32));
    if (_chance(scores.board[5]) < 0.5) return null;
    final turns = _highest(scores.board, 1, 5) - 1;
    if (turns > 0) {
      // The picture is on its side, or upside down.
      corners = [for (var i = 0; i < 4; i++) corners[(i + turns) % 4]];
      scores = _read(pixels.straightened(corners, square: 32));
    }
    return boardFrom(scores, corners);
  }

  static const _corners = [(0.0, 0.0), (8.0, 0.0), (8.0, 8.0), (0.0, 8.0)];
}

/// What can be on a square, in the order of the network.
const _kinds = [
  null,
  Piece.whitePawn,
  Piece.whiteKnight,
  Piece.whiteBishop,
  Piece.whiteRook,
  Piece.whiteQueen,
  Piece.whiteKing,
  Piece.blackPawn,
  Piece.blackKnight,
  Piece.blackBishop,
  Piece.blackRook,
  Piece.blackQueen,
  Piece.blackKing,
];

/// The network is a bit too sure of what it says. Scores are divided by this, which `tool/scanner/measure.py` found.
const _doubt = 1.0;

/// Makes a board of what the network said about it.
FoundBoard boardFrom(BoardScores scores, List<Offset> corners) {
  final chances = _chances(scores.squares);
  final bottom = scores.board[0] > 0 ? Side.black : Side.white;
  final squares = [
    for (final square in Square.values)
      // The network counts from the top left of the picture.
      if (bottom == Side.white ? square ^ 56 : square ^ 7 case final place)
        if (_highest(chances, place * _kinds.length, (place + 1) * _kinds.length) case final best)
          (
            piece: _kinds[best % _kinds.length],
            certainty: chances[best],
            isMarked: scores.squares[place * 14 + 13] > 0,
          ),
  ];
  return FoundBoard(corners: corners, squares: squares, bottom: bottom, turn: turnFrom(squares));
}

/// How likely each of the [_kinds] is on each square, from the top left of the picture.
///
/// With some sense for chess: pawns are never on the first and the last rank, and a side has one king. So a second king
/// is rather the next best thing, and if there is none, it is what looks most like one.
Float32List _chances(Float32List scores) {
  final count = _kinds.length;
  final result = Float32List(64 * count);
  void change(int place, int kind, double times) {
    final start = place * count;
    result[start + kind] *= times;
    var sum = 0.0;
    for (var i = start; i < start + count; i++) {
      sum += result[i];
    }
    for (var i = start; i < start + count; i++) {
      result[i] /= sum;
    }
  }

  for (var place = 0; place < 64; place++) {
    final start = place * 14;
    final best = scores[_highest(scores, start, start + count)];
    for (var i = 0; i < count; i++) {
      result[place * count + i] = math.exp((scores[start + i] - best) / _doubt);
    }
    final isAtEdge = place < 8 || place >= 56;
    change(place, _kinds.indexOf(Piece.whitePawn), isAtEdge ? 0.01 : 1);
    change(place, _kinds.indexOf(Piece.blackPawn), isAtEdge ? 0.01 : 1);
  }

  for (final piece in const [Piece.whiteKing, Piece.blackKing]) {
    final king = _kinds.indexOf(piece);
    double chance(int place) => result[place * count + king];

    /// Compared to what is most likely there.
    double part(int place) =>
        chance(place) / result[_highest(result, place * count, (place + 1) * count)];

    final places = [for (var place = 0; place < 64; place++) place];
    if (places.any((it) => part(it) == 1)) {
      final best = places
          .where((it) => part(it) == 1)
          .reduce((a, b) => chance(a) >= chance(b) ? a : b);
      places.where((it) => it != best).forEach((it) => change(it, king, 0.02));
    } else {
      final best = places.reduce((a, b) => part(a) >= part(b) ? a : b);
      if (part(best) > 0.02) change(best, king, 50);
    }
  }
  return result;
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

double _chance(double score) => 1 / (1 + math.exp(-score));

/// Where the highest of the numbers from [start] to before [end] is.
int _highest(Float32List numbers, int start, int end) {
  var best = start;
  for (var i = start + 1; i < end; i++) {
    if (numbers[i] > numbers[best]) best = i;
  }
  return best;
}
