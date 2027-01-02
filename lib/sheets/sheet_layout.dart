import 'dart:math' as math;
import 'dart:ui';

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/sheets/sheet_fonts.dart';
import 'package:rooklab/sheets/sheet_page.dart';
import 'package:rooklab/sheets/solution_text.dart';

/// Works out what is where on every page of a sheet.
///
/// Words that the [fonts] do not know how to write are in [SheetFonts.missing] afterwards. When those are drawn, it has to
/// be done again.
List<SheetPage> layOutSheet(
  List<SheetEntry> entries,
  SheetOptions options, {
  required Size paper,
  required SheetFonts fonts,
  required AppLocalizations l10n,
}) => _Layout(entries, options, paper: paper, fonts: fonts, l10n: l10n).pages();

class _Layout {
  _Layout(
    this.entries,
    this.options, {
    required this.paper,
    required this.fonts,
    required this.l10n,
  });

  final List<SheetEntry> entries;
  final SheetOptions options;
  final Size paper;
  final SheetFonts fonts;
  final AppLocalizations l10n;

  /// Every printer can reach this far.
  static const _margin = 40.0;

  /// Between two exercises, or two columns of text.
  static const _gap = 22.0;
  static const _rowGap = 14.0;

  /// From one line of text to the next, in parts of its size.
  static const _lineHeight = 1.35;

  /// From one line to write on to the next. Children need this much.
  static const _writingLine = 18.0;
  static const _maxWritingLines = 12;

  /// How wide the lines are at least if they are beside a board.
  static const _linesBeside = 170.0;

  /// A board that is larger than this looks silly, and leaves no room for the lines.
  static const _largestBoard = 400.0;

  static const _faint = 0.35;
  static const _darkSquare = 0.78;

  /// Where the header and the footer are not.
  late final Rect _body = Rect.fromLTRB(
    _margin,
    _margin + (options.header.trim().isEmpty ? 0 : 22),
    paper.width - _margin,
    paper.height - _margin - 16,
  );

  List<SheetPage> pages() {
    final pages = [..._exercises(), if (options.hasSolutions) ..._solutions()];
    return [
      for (final (index, marks) in pages.indexed)
        SheetPage(paper, [...marks, ..._frame(index + 1, of: pages.length)]),
    ];
  }

  /// What is at the top and the bottom of every page.
  List<SheetMark> _frame(int page, {required int of}) {
    final number = '$page / $of';
    final numberWidth = fonts.widthOf(number, 9);
    final bottom = paper.height - _margin;
    return [
      if (options.header.trim() case final header when header.isNotEmpty)
        ..._line(
          header,
          at: Offset(_margin, _margin + 11),
          size: 13,
          width: _body.width,
          isBold: true,
        ),
      ..._line(
        options.footer.trim(),
        at: Offset(_margin, bottom),
        size: 9,
        width: _body.width - numberWidth - _gap,
        grey: _faint,
      ),
      ..._line(
        number,
        at: Offset(paper.width - _margin - numberWidth, bottom),
        size: 9,
        width: numberWidth,
        grey: _faint,
      ),
    ];
  }

  // The exercises.

  static (int columns, int rows) _grid(int perPage) => switch (perPage) {
    <= 1 => (1, 1),
    2 => (1, 2),
    <= 4 => (2, 2),
    <= 6 => (2, 3),
    <= 9 => (3, 3),
    _ => (3, 4),
  };

  /// The room for one exercise.
  late final Size _cell = switch (_grid(options.perPage)) {
    (final columns, final rows) => Size(
      (_body.width - (columns - 1) * _gap) / columns,
      (_body.height - (rows - 1) * _rowGap) / rows,
    ),
  };

  List<List<SheetMark>> _exercises() {
    final (columns, rows) = _grid(options.perPage);
    final perPage = columns * rows;
    return [
      for (var first = 0; first < math.max(1, entries.length); first += perPage)
        [
          for (var i = first; i < math.min(first + perPage, entries.length); i++)
            ..._exercise(
              i,
              _body.topLeft +
                      Offset(
                        (i - first) % columns * (_cell.width + _gap),
                        (i - first) ~/ columns * (_cell.height + _rowGap),
                      ) &
                  _cell,
            ),
        ],
    ];
  }

  /// How large the text at a diagram is.
  late final double _captionSize = switch (options.perPage) {
    <= 2 => 13,
    <= 6 => 10.5,
    _ => 9,
  };

  late final double _playersSize = _captionSize * 0.9;

  /// The numbers and letters beside a board.
  late final double _coordinateSize = switch (options.perPage) {
    <= 2 => 9,
    <= 6 => 7,
    _ => 6,
  };

  /// The room for the numbers to the left of a board.
  late final double _rankWidth = _coordinateSize * 1.3;

  /// The room for the letters below it.
  late final double _fileHeight = _coordinateSize * 1.5;

  /// The room for the sign for the side to move, to its right.
  static const _turnWidth = 14.0;

  late final double _numberWidth = fonts.widthOf('${entries.length}. ', _captionSize) + 2;
  late final double _textWidth = _cell.width - _rankWidth;

  int _captionLinesOf(SheetEntry entry) =>
      _linesFor(_captionOf(entry), size: _captionSize, width: _textWidth - _numberWidth);

  int _playersLinesOf(SheetEntry entry) => options.showsPlayers
      ? _linesFor(_playersOf(entry), size: _playersSize, width: _textWidth)
      : 0;

  /// A second line is enough for almost every text.
  int _linesFor(String text, {required double size, required double width}) {
    final words = _wordsOf(text);
    if (words.isEmpty) return 0;
    final widths = [for (final word in words) fonts.widthOf(word, size)];
    final spaces = (words.length - 1) * fonts.widthOf(' ', size);
    return widths.fold(spaces, (sum, width) => sum + width) > width ? 2 : 1;
  }

  double _heightOfText({required int caption, required int players}) =>
      (caption * _captionSize + players * _playersSize) * _lineHeight;

  /// All exercises leave the same room for the text, so that the boards are in rows.
  late final double _captionHeight =
      4 +
      _heightOfText(
        caption: entries.map(_captionLinesOf).fold(0, math.max),
        players: entries.map(_playersLinesOf).fold(0, math.max),
      );

  String _captionOf(SheetEntry entry) => switch (entry.title?.trim()) {
    final title? when title.isNotEmpty => title,
    _ => entry.game.start.position.turn == Side.white ? l10n.whiteToMove : l10n.blackToMove,
  };

  String _playersOf(SheetEntry entry) =>
      [?entry.game.tags.players, ?entry.game.tags.occasion(l10n)].join(', ');

  /// How large the boards are, and whether the lines to write on are beside them and not below. They are where they leave
  /// more room for the board.
  late final ({double board, bool hasLinesBeside}) _shape = () {
    final fewestLines = switch (options.perPage) {
      <= 2 => 4,
      <= 9 => 2,
      _ => 1,
    };
    final width = math.min(_largestBoard, _textWidth - _turnWidth);
    final height = _cell.height - _captionHeight - _fileHeight;
    if (!options.hasLines) return (board: math.min(width, height), hasLinesBeside: false);
    final below = math.min(width, height - fewestLines * _writingLine);
    final beside = math.min(_textWidth - _turnWidth - _linesBeside, height);
    return beside > below
        ? (board: beside, hasLinesBeside: true)
        : (board: below, hasLinesBeside: false);
  }();

  List<SheetMark> _exercise(int index, Rect cell) {
    final entry = entries[index];
    final position = entry.game.start.position;
    final (:board, :hasLinesBeside) = _shape;
    final squares = Rect.fromLTWH(cell.left + _rankWidth, cell.top + _captionHeight, board, board);
    final orientation = options.isSeenFromTurn ? position.turn : Side.white;
    final captionLines = _captionLinesOf(entry);
    final playersLines = _playersLinesOf(entry);
    // The text is right above its board.
    final text = Offset(
      squares.left,
      squares.top - 4 - _heightOfText(caption: captionLines, players: playersLines),
    );
    return [
      ..._line(
        '${index + 1}.',
        at: text + Offset(0, _captionSize),
        size: _captionSize,
        width: _numberWidth,
        isBold: true,
      ),
      ..._lines(
        _captionOf(entry),
        at: text + Offset(_numberWidth, _captionSize),
        size: _captionSize,
        width: _textWidth - _numberWidth,
        max: captionLines,
      ),
      if (playersLines > 0)
        ..._lines(
          _playersOf(entry),
          at: text + Offset(0, captionLines * _captionSize * _lineHeight + _playersSize),
          size: _playersSize,
          width: _textWidth,
          max: playersLines,
          grey: _faint,
        ),
      ..._board(squares, position.board, orientation),
      ..._turn(squares, position.turn, orientation),
      if (options.hasLines)
        ...hasLinesBeside
            ? _linesToWriteOn(
                Rect.fromLTRB(
                  squares.right + _turnWidth + 10,
                  squares.top,
                  cell.right,
                  squares.bottom + 1,
                ),
              )
            : _linesToWriteOn(
                Rect.fromLTRB(
                  squares.left,
                  squares.bottom + _fileHeight,
                  cell.right,
                  cell.bottom + 1,
                ),
              ),
    ];
  }

  Iterable<SheetMark> _linesToWriteOn(Rect room) sync* {
    final count = math.min(room.height ~/ _writingLine, _maxWritingLines);
    for (var i = 1; i <= count; i++) {
      final y = room.top + i * _writingLine;
      yield SheetLine(Offset(room.left, y), Offset(room.right, y), grey: 0.5);
    }
  }

  Iterable<SheetMark> _board(Rect squares, Board board, Side orientation) sync* {
    final size = squares.width / 8;
    Rect at(int column, int row) =>
        squares.topLeft + Offset(column * size, row * size) & Size.square(size);
    Square squareAt(int column, int row) => orientation == Side.white
        ? Square.fromCoords(File(column), Rank(7 - row))
        : Square.fromCoords(File(7 - column), Rank(row));

    for (var row = 0; row < 8; row++) {
      for (var column = 0; column < 8; column++) {
        if ((row + column).isOdd) yield SheetBox(at(column, row), fill: _darkSquare);
      }
    }
    yield SheetBox(squares, stroke: 0.9);
    for (var row = 0; row < 8; row++) {
      for (var column = 0; column < 8; column++) {
        if (board.pieceAt(squareAt(column, row)) case final piece?) {
          yield SheetPiece(piece, at(column, row));
        }
      }
    }
    for (var i = 0; i < 8; i++) {
      final rank = squareAt(0, i).rank.name;
      final file = squareAt(i, 7).file.name;
      yield SheetText(
        rank,
        start: Offset(
          squares.left - _coordinateSize * 0.45 - fonts.widthOf(rank, _coordinateSize),
          squares.top + (i + 0.5) * size + _coordinateSize * 0.35,
        ),
        size: _coordinateSize,
        grey: _faint,
      );
      yield SheetText(
        file,
        start: Offset(
          squares.left + (i + 0.5) * size - fonts.widthOf(file, _coordinateSize) / 2,
          squares.bottom + _coordinateSize * 1.15,
        ),
        size: _coordinateSize,
        grey: _faint,
      );
    }
  }

  /// A white or a black square beside the board, where the side to move is. Books have had that for a long time.
  Iterable<SheetMark> _turn(Rect squares, Side turn, Side orientation) sync* {
    const size = 7.5;
    yield SheetBox(
      Offset(squares.right + 5, turn == orientation ? squares.bottom - size - 1 : squares.top + 1) &
          const Size.square(size),
      fill: turn == Side.white ? 1 : 0,
      stroke: 0.9,
    );
  }

  // The solutions.

  static const _solutionSize = 9.5;
  static const _solutionHeight = 13.5;

  List<List<SheetMark>> _solutions() {
    final solutions = [
      for (final (index, entry) in entries.indexed)
        if (solutionOf(entry.game.start) case final words when words.isNotEmpty)
          (number: '${index + 1}.', words: words),
    ];
    if (solutions.isEmpty) return const [];

    final width = (_body.width - _gap) / 2;
    const indent = 20.0;
    final pages = [
      [
        SheetText(
          l10n.sheetSolutions,
          start: _body.topLeft + const Offset(0, 14),
          size: 16,
          isBold: true,
        ),
      ],
    ];
    const headline = 30.0;
    var column = 0;
    var y = _body.top + headline + _solutionSize;

    void nextLine() {
      y += _solutionHeight;
      if (y <= _body.bottom) return;
      if (++column == 2) {
        pages.add([]);
        column = 0;
      }
      y = _body.top + (pages.length == 1 ? headline : 0) + _solutionSize;
    }

    for (final (index, (:number, :words)) in solutions.indexed) {
      if (index > 0) {
        nextLine();
        // A little room between two solutions, unless they are in two columns.
        if (y > _body.top + headline + _solutionSize) y += 5;
      }
      double left() => _body.left + column * (width + _gap);
      pages.last.add(
        SheetText(number, start: Offset(left(), y), size: _solutionSize, isBold: true),
      );
      var x = indent;
      for (final (:text, :isMainLine) in words) {
        for (final part in _partsOf(text, _solutionSize, width - indent)) {
          final partWidth = fonts.widthOf(part, _solutionSize);
          if (x > indent && x + partWidth > width) {
            nextLine();
            x = indent;
          }
          pages.last.add(
            SheetText(part, start: Offset(left() + x, y), size: _solutionSize, isBold: isMainLine),
          );
          x += partWidth + fonts.widthOf(' ', _solutionSize);
        }
      }
    }
    return pages;
  }

  // Text.

  static List<String> _wordsOf(String text) => [
    for (final word in text.split(RegExp(r'\s+')))
      if (word.isNotEmpty) word,
  ];

  /// A [word] that is too long for a line, such as an address, in parts that are not.
  Iterable<String> _partsOf(String word, double size, double width) sync* {
    var rest = word;
    while (rest.length > 1 && fonts.widthOf(rest, size) > width) {
      var end = (rest.length * width / fonts.widthOf(rest, size)).floor().clamp(1, rest.length - 1);
      // Some signs are two units long, and half of one is nothing.
      if (end > 1 && (rest.codeUnitAt(end - 1) & 0xfc00) == 0xd800) end--;
      yield rest.substring(0, end);
      rest = rest.substring(end);
    }
    yield rest;
  }

  /// One line of [text], of which the end is left out if it is longer than [width].
  List<SheetMark> _line(
    String text, {
    required Offset at,
    required double size,
    required double width,
    bool isBold = false,
    double grey = 0,
  }) => _lines(text, at: at, size: size, width: width, max: 1, isBold: isBold, grey: grey);

  /// Up to [max] lines.
  List<SheetMark> _lines(
    String text, {
    required Offset at,
    required double size,
    required double width,
    required int max,
    bool isBold = false,
    double grey = 0,
  }) {
    final marks = <SheetMark>[];
    final space = fonts.widthOf(' ', size);
    final words = _wordsOf(text);
    var x = 0.0;
    var line = 0;
    void add(String word) {
      marks.add(
        SheetText(
          word,
          start: at + Offset(x, line * size * _lineHeight),
          size: size,
          isBold: isBold,
          grey: grey,
        ),
      );
      x += fonts.widthOf(word, size) + space;
    }

    for (final word in words) {
      final wordWidth = fonts.widthOf(word, size);
      // The widths are not exact to the last digit.
      if (x + wordWidth > width + 0.01) {
        if (line + 1 == max || x == 0) {
          add('…');
          break;
        }
        line++;
        x = 0;
      }
      add(word);
    }
    return marks;
  }
}
