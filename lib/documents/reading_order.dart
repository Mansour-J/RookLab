import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';

/// The boards that were [found] on a page, in the order in which one reads them: in a book with columns, all of the first
/// column come before those of the second one. Exercises in a grid are numbered row by row.
///
/// Where the boards are does not say whether there are columns. A book with one column can have a board at the left, and
/// the next one at the right further down. What says so is the paper between them: no line of text goes across it.
List<FoundBoard> inReadingOrder(List<FoundBoard> found, Picture picture) {
  if (found.length < 2) return found;
  final page = _Page(picture);
  return [
    for (final (:board, area: _) in _order([for (final it in found) _place(it)], page)) board,
  ];
}

typedef _Placed = ({FoundBoard board, Rect area});

_Placed _place(FoundBoard board) {
  final xs = board.corners.map((it) => it.dx);
  final ys = board.corners.map((it) => it.dy);
  final topLeft = Offset(xs.reduce(math.min), ys.reduce(math.min));
  return (
    board: board,
    area: Rect.fromPoints(topLeft, Offset(xs.reduce(math.max), ys.reduce(math.max))),
  );
}

List<_Placed> _order(List<_Placed> placed, _Page page) {
  if (placed.length < 2) return placed;
  // One that is as wide as several columns ends them. They begin again below it.
  for (final wide in placed) {
    final below = [
      for (final other in placed)
        if (other != wide && _isOneColumn(wide.area, other.area)) other,
    ];
    if (below.any((a) => below.any((b) => !_isOneColumn(a.area, b.area)))) {
      final middle = wide.area.center.dy;
      final others = placed.where((it) => it != wide);
      return [
        ..._order(others.where((it) => it.area.center.dy < middle).toList(), page),
        wide,
        ..._order(others.where((it) => it.area.center.dy >= middle).toList(), page),
      ];
    }
  }
  final columns = <List<_Placed>>[];
  for (final it in [...placed]..sort(_byHeight)) {
    final column = columns.where((column) => _isOneColumn(column.first.area, it.area)).firstOrNull;
    column == null ? columns.add([it]) : column.add(it);
  }
  columns.sort((a, b) => a.first.area.center.dx.compareTo(b.first.area.center.dx));
  if (_rowsOf(columns, page) case final rows?) return rows;
  // A line of text that goes from one column into the next one ends them too.
  for (var i = 1; i < columns.length; i++) {
    final middles = [for (final it in placed) it.area.center.dy]..sort();
    final line = page.lineBetween(
      columns[i - 1].map((it) => it.area.right).reduce(math.max),
      columns[i].map((it) => it.area.left).reduce(math.min),
      // So that there is at least one on either side of it.
      from: middles.first.ceil() + 1,
      to: middles.last.floor(),
    );
    if (line == null) continue;
    return [
      ..._order(placed.where((it) => it.area.center.dy < line).toList(), page),
      ..._order(placed.where((it) => it.area.center.dy >= line).toList(), page),
    ];
  }
  return columns.expand((it) => it).toList();
}

/// The boards of these [columns] row by row, if they are exercises in a grid. Null if they are not.
///
/// Two columns of text can have boards at the same height too, but there is more text between those.
List<_Placed>? _rowsOf(List<List<_Placed>> columns, _Page page) {
  if (columns.length < 2) return null;
  final rows = <List<_Placed>>[];
  for (final it in [...columns.expand((it) => it)]..sort(_byHeight)) {
    final last = rows.lastOrNull?.last.area;
    // Each is compared to the one before, because all of a crooked row are not at the same height.
    last != null && it.area.center.dy - last.center.dy < it.area.height * 0.25
        ? rows.last.add(it)
        : rows.add([it]);
  }
  // The eyes can have missed some, and the last row need not be full.
  final full = rows.take(rows.length - 1).where((it) => it.length > 1).length;
  if (rows.length < 2 || full * 2 < rows.length - 1) return null;
  for (var i = 1; i < rows.length; i++) {
    final down = rows[i].first.area.center.dy - rows[i - 1].first.area.center.dy;
    if (down < rows[i].first.area.height * 0.8) return null;
  }
  for (final column in columns) {
    for (var i = 1; i < column.length; i++) {
      final (above, below) = (column[i - 1], column[i]);
      final row = rows.indexWhere((it) => it.contains(above));
      if (rows[row].contains(below)) return null;
      if (!rows[row + 1].contains(below)) continue;
      final room = Rect.fromLTRB(
        math.max(above.area.left, below.area.left),
        above.area.bottom,
        math.min(above.area.right, below.area.right),
        below.area.top,
      );
      if (page.textIn(room) > above.area.height * _mostText(columns.length)) return null;
    }
  }
  return [
    for (final row in rows) ...row..sort((a, b) => a.area.center.dx.compareTo(b.area.center.dx)),
  ];
}

/// How much text there is at most between two exercises, in parts of the height of a board. Where text fills the paper,
/// its lines are about half of that. So this is half a board of it. Three boards in a row are small, but what is written
/// above them is not.
double _mostText(int columns) => columns > 2 ? 0.4 : 0.25;

int _byHeight(_Placed a, _Placed b) => a.area.center.dy.compareTo(b.area.center.dy);

/// Whether one of two boards is below the other. On a crooked page, the columns can overlap a little.
bool _isOneColumn(Rect a, Rect b) =>
    math.min(a.right, b.right) - math.max(a.left, b.left) > math.min(a.width, b.width) * 0.3;

/// Looks for text on the page.
final class _Page {
  _Page(this._picture);

  final Picture _picture;

  int _lightOf(int x, int y) {
    final at = (y * _picture.width + x) * 4;
    final pixels = _picture.pixels;
    return (pixels[at] * 3 + pixels[at + 1] * 6 + pixels[at + 2]) ~/ 10;
  }

  /// How high the lines of text in this [room] are together, without the paper between them. Lines to write on are thin,
  /// so they do not count for much.
  double textIn(Rect room) {
    final left = room.left.round().clamp(0, _picture.width);
    final width = room.right.round().clamp(0, _picture.width) - left;
    final top = room.top.round().clamp(0, _picture.height);
    final bottom = room.bottom.round().clamp(0, _picture.height);
    if (width < _strips || bottom <= top) return 0;
    final ink = _inkOf(left, width, top, bottom);
    var inked = 0;
    // In narrow strips, because in a wide one even a thin line that is crooked covers everything.
    for (var strip = 0; strip < _strips; strip++) {
      final end = left + width * (strip + 1) ~/ _strips;
      for (var y = top; y < bottom; y++) {
        for (var x = left + width * strip ~/ _strips; x < end; x++) {
          if (_lightOf(x, y) >= ink) continue;
          inked++;
          break;
        }
      }
    }
    return inked / _strips;
  }

  static const _strips = 6;

  /// Where a line goes across everything between [left] and [right], below [from] and above [to]. Null if there is a gap
  /// from one end to the other.
  double? lineBetween(double left, double right, {required int from, required int to}) {
    final first = left.round().clamp(0, _picture.width);
    final width = right.round().clamp(0, _picture.width) - first;
    // Wider than the space between two words, and narrower than that between two columns.
    final gap = math.min(width, math.max(3, (_picture.width * 0.014).round()));
    if (gap < 1 || to <= from) return null;
    final ink = _inkOf(first, width, from, to);

    // The place for the gap with the fewest rows that have ink in it.
    final inked = Int32List(width - gap + 1);
    for (var y = from; y < to; y++) {
      var last = -1;
      for (var x = 0; x < width; x++) {
        if (_lightOf(first + x, y) < ink) last = x;
        final place = x - gap + 1;
        if (place >= 0 && last >= place) inked[place]++;
      }
    }
    final best = first + inked.indexOf(inked.reduce(math.min));
    bool hasInk(int y) {
      for (var x = best; x < best + gap; x++) {
        if (_lightOf(x, y) < ink) return true;
      }
      return false;
    }

    // A speck of dust is no line.
    final height = math.max(2, _picture.height * 0.002);
    for (var y = from, start = from; y < to; y++) {
      if (!hasInk(y)) {
        start = y + 1;
      } else if (y + 1 - start >= height) {
        return (start + y) / 2;
      }
    }
    return null;
  }

  /// What is darker than this is not paper. Photos that were taken in the evening have dark paper.
  double _inkOf(int first, int width, int from, int to) {
    final lights = Int32List(256);
    var total = 0;
    for (var y = from; y < to; y += 2) {
      for (var x = first; x < first + width; x += 2) {
        lights[_lightOf(x, y)]++;
        total++;
      }
    }
    var paper = 255;
    for (var seen = lights[255]; seen < total * 0.3; seen += lights[paper]) {
      paper--;
    }
    return paper * 0.65;
  }
}
