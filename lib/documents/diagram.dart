import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/guess_setup.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/storage/document_table.dart';

/// A chessboard that is printed in a book.
final class Diagram {
  Diagram(DiagramRow row)
    : place = row.place,
      fen = row.fen,
      certainty = row.certainty,
      isCorrected = row.isCorrected,
      note = row.note,
      _numbers = [for (final number in row.corners.split(' ')) double.tryParse(number) ?? 0];

  final DiagramPlace place;

  /// What is on it, which need not be a legal position.
  final String fen;

  /// How sure the eyes were of the square that they were least sure of, from 0 to 1. What the user has corrected is
  /// certain.
  final double certainty;
  final bool isCorrected;
  final String? note;

  final List<double> _numbers;

  /// Where the squares a8, h8, h1 and a1 are, as parts of the width and the height of the page. So they also say which
  /// side is at the bottom. In a flowing text, they are parts of a [picture] in it.
  late final List<Offset> corners = [
    for (var i = 0; i < 8; i += 2)
      Offset(_numbers.elementAtOrNull(i) ?? 0, _numbers.elementAtOrNull(i + 1) ?? 0),
  ];

  /// Which picture of the page it is in. The first is 0, and so is that of a printed page, which is one picture.
  int get picture => (_numbers.elementAtOrNull(8) ?? 0).toInt();

  /// The area that it covers.
  late final Rect area = _areaOf(corners);

  Side get bottom => corners[0].dy <= corners[2].dy ? Side.white : Side.black;

  /// Whether the user has said that this is no diagram. It stays known, so that the eyes do not find it again.
  bool get isNone => fen.isEmpty;

  /// Null if it is not legal, say because a piece was not recognised.
  late final Position? position = () {
    try {
      return readGame(fen).game.position;
    } on GameTextException {
      return null;
    }
  }();

  late final Board board = isNone ? Board.empty : Setup.parseFen(fen).board;

  /// Whether a careful reader should look at it again.
  bool get isUnsure => !isCorrected && (certainty < 0.5 || position == null);

  /// The same as the eyes say it, in a [picture] of the page. They did not keep how sure they were of each square.
  FoundBoard inPicture(Picture picture) {
    final inPixels = [
      for (final corner in corners) Offset(corner.dx * picture.width, corner.dy * picture.height),
    ];
    return FoundBoard(
      corners: bottom == Side.white ? inPixels : _turned(inPixels),
      squares: [
        for (final square in Square.values)
          (piece: board.pieceAt(square), certainty: isCorrected ? 1 : certainty, isMarked: false),
      ],
      bottom: bottom,
      turn: Setup.parseFen(fen).turn,
    );
  }
}

Rect _areaOf(List<Offset> corners) {
  final xs = corners.map((it) => it.dx);
  final ys = corners.map((it) => it.dy);
  return Rect.fromLTRB(
    xs.reduce(math.min),
    ys.reduce(math.min),
    xs.reduce(math.max),
    ys.reduce(math.max),
  );
}

List<T> _turned<T>(List<T> corners) => [...corners.skip(2), ...corners.take(2)];

/// What the eyes have [found] in a [picture], as it is kept. [number] says which picture of the page that was.
NewDiagram diagramOf(FoundBoard found, Picture picture, {int number = 0}) => (
  corners: writeCorners(
    [
      for (final corner in found.corners)
        Offset(corner.dx / picture.width, corner.dy / picture.height),
    ],
    bottom: found.bottom,
    picture: number,
  ),
  fen: guessSetup(found).fen,
  certainty: found.certainty,
);

/// A diagram that a text has in letters, so that nobody has to guess what is on it.
NewDiagram writtenDiagram(String pieces, {required int number}) {
  final board = Board.parseFen(pieces);
  final found = FoundBoard(
    corners: const [Offset.zero, Offset(1, 0), Offset(1, 1), Offset(0, 1)],
    squares: [
      for (final square in Square.values)
        (piece: board.pieceAt(square), certainty: 1, isMarked: false),
    ],
  );
  return (
    corners: writeCorners(found.corners, bottom: Side.white, picture: number),
    fen: guessSetup(found).fen,
    certainty: 1,
  );
}

/// The corners as they are printed, from the top left, in the form that `Diagram.corners` reads.
String writeCorners(List<Offset> corners, {required Side bottom, int picture = 0}) => [
  for (final corner in bottom == Side.white ? corners : _turned(corners)) ...[
    _short(corner.dx),
    _short(corner.dy),
  ],
  if (picture > 0) picture,
].join(' ');

/// A thousandth of a page is less than anybody can see, and there can be thousands of diagrams.
String _short(double number) => number.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');

/// What changes on a page when newer eyes have [found] these diagrams on it. Nothing that the user has written or
/// corrected gets lost, and a diagram keeps its number.
({Map<int, NewDiagram> diagrams, Set<int> removed}) updateDiagrams(
  List<Diagram> earlier,
  List<NewDiagram> found,
) {
  final left = [...found];
  final diagrams = <int, NewDiagram>{};
  final removed = <int>{};
  for (final diagram in earlier) {
    final index = left.indexWhere((it) => _isSame(diagram, it));
    final again = index < 0 ? null : left.removeAt(index);
    if (diagram.isCorrected) continue;
    if (again != null) {
      diagrams[diagram.place.number] = again;
    } else if (diagram.note == null) {
      removed.add(diagram.place.number);
    }
  }
  var number = earlier.fold(0, (last, it) => math.max(last, it.place.number));
  for (final diagram in left) {
    diagrams[++number] = diagram;
  }
  return (diagrams: diagrams, removed: removed);
}

bool _isSame(Diagram earlier, NewDiagram later) {
  final other = Diagram((
    place: earlier.place,
    corners: later.corners,
    fen: later.fen,
    certainty: later.certainty,
    isCorrected: false,
    note: null,
  ));
  return earlier.picture == other.picture &&
      (earlier.area.contains(other.area.center) || other.area.contains(earlier.area.center));
}
