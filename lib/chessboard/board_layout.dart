import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Places a board and what belongs to it. Where there is width to spare, that goes into a panel beside
/// the board, and otherwise above and below it.
///
/// ```text
/// ┌────────┐ ┌──────────┐        ┌──────────┐
/// │        │ │ header   │        │ header   │
/// │        │ ├──────────┤        ├──────────┤
/// │ board  │ │ moves    │        │ board    │
/// │        │ ├──────────┤        │          │
/// │        │ │ engine   │        ├──────────┤
/// │        │ ├──────────┤        │ controls │
/// │        │ │ controls │        ├──────────┤
/// └────────┘ └──────────┘        │ engine   │
///                                ├──────────┤
///                                │ moves    │
///                                └──────────┘
/// ```
///
/// In a small window the board comes first, then the controls, then the header, then the moves. What
/// has no room is still there, but has no height. If the layout removed it, a text field in it would
/// lose the focus, which closes the keyboard of a phone, which makes room for the text field again.
class BoardLayout extends StatelessWidget {
  const BoardLayout({
    super.key,
    required this.board,
    required this.header,
    this.controls,
    this.controlsBelow,
    this.controlsHeight = _barHeight,
    required this.moves,
    this.movesBelow,
    this.minMovesHeight = _minMovesHeight,
    this.engine,
    this.hasEngineBelow = true,
    this.evaluationBar,
  });

  /// Laid out as a square.
  final Widget board;

  /// As high as it wants to be.
  final Widget header;

  /// As high as they want to be. Null if the [moves] have them, because they belong somewhere else.
  final Widget? controls;

  /// Takes the place of the [controls] below the board, where there is another shape to fill than in
  /// the panel beside it.
  final Widget? controlsBelow;

  /// About how high the [controls] usually are, to give the board the right size. The board does not
  /// change when they get higher for a while, for example to explain something.
  final double controlsHeight;

  /// Gets the height that is left, so it should scroll.
  final Widget moves;

  /// Takes the place of the [moves] below the board.
  final Widget? movesBelow;

  /// The board gets smaller to leave this much below it, though not smaller than is comfortable.
  final double minMovesHeight;

  /// As high as it wants to be, if there is room for it and a move or two. Always next to the controls,
  /// so that nothing else moves when it comes and goes.
  final Widget? engine;

  /// Whether the [engine] also has its place below the board, and is not a part of [movesBelow].
  final bool hasEngineBelow;

  /// Drawn into the space beside the board, or along its upper edge. Takes no room of its own.
  final Widget? evaluationBar;

  /// What a panel beside the board needs at least, with the space between them.
  static const minWidthBeside = _gap + _minPanelWidth;

  static const _gap = 24.0;
  static const _minPanelWidth = 320.0;
  static const _maxPanelWidth = 420.0;

  /// Room for one or two moves.
  static const _minMovesHeight = 56.0;

  /// Room for the best line of the engine.
  static const _minEngineHeight = 44.0;

  /// How wide the bar is beside the board.
  static const _barWidth = 12.0;

  /// How high the bar is above the board.
  static const _flatBarHeight = 6.0;

  /// About how high a row of buttons is, such as the header.
  static const _barHeight = 56.0;

  /// The board does not get smaller than this to make room for the moves.
  static const _comfortableBoard = 240.0;

  /// The board does not get smaller than this to make room for the header.
  static const _minBoard = 160.0;

  /// Whether the board gets larger with everything else beside it than above and below it.
  static bool _isLargerBeside(Size size, double controls, double moves) {
    final header = _hasHeader(size, controls) ? _barHeight : 0.0;
    return _boardBeside(size) >
        _boardBelow(header, size, controls, usualControls: controls, moves: moves);
  }

  /// How large the board is with a panel beside it.
  static double _boardBeside(Size size) =>
      math.min(size.height, size.width - _gap - _minPanelWidth);

  /// How large the board is below a [header], and above the [controls] and the moves.
  static double _boardBelow(
    double header,
    Size size,
    double controls, {
    required double usualControls,
    required double moves,
  }) {
    final room = size.height - header;
    // Controls that are higher than usual take that from the moves.
    final below = math.max(controls, (room - _comfortableBoard).clamp(0, usualControls + moves));
    return math.min(size.width, room - below);
  }

  /// Whether there is room for a header above the board.
  static bool _hasHeader(Size size, double controls) =>
      size.height - controls - _barHeight >= _minBoard;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final isBeside = _isLargerBeside(size, controlsHeight, minMovesHeight);

      final line = BorderSide(color: Theme.of(context).colorScheme.outlineVariant);
      return BoardPlace(
        isBeside: isBeside,
        height: isBeside ? _boardBeside(size) : size.height,
        child: CustomMultiChildLayout(
          delegate: _BoardLayoutDelegate(
            isBeside: isBeside,
            controlsHeight: controlsHeight,
            minMovesHeight: minMovesHeight,
            pixelRatio: MediaQuery.devicePixelRatioOf(context),
          ),
          children: [
            if (isBeside)
              LayoutId(
                id: _Part.panel,
                child: const Card(child: SizedBox.expand()),
              ),
            LayoutId(
              id: _Part.header,
              child: _Bar(child: header),
            ),
            LayoutId(id: _Part.board, child: board),
            if (isBeside ? controls : controlsBelow ?? controls case final controls?)
              LayoutId(
                id: _Part.controls,
                child: _Bar(child: controls),
              ),
            if (engine case final engine? when isBeside || hasEngineBelow)
              LayoutId(
                id: _Part.engine,
                child: _Bar(child: engine),
              ),
            if (evaluationBar case final bar?) LayoutId(id: _Part.evaluationBar, child: bar),
            LayoutId(
              id: _Part.moves,
              child: ClipRect(
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border(
                      top: line,
                      bottom: isBeside && controls != null ? line : BorderSide.none,
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: isBeside ? moves : movesBelow ?? moves,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Tells what is around a board where it is.
class BoardPlace extends InheritedWidget {
  const BoardPlace({super.key, required this.isBeside, required this.height, required super.child});

  /// Whether it is in a panel beside the board, and not above or below it.
  final bool isBeside;

  /// How high the panel is, or everything together.
  final double height;

  static BoardPlace? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BoardPlace>();

  @override
  bool updateShouldNotify(BoardPlace old) => old.isBeside != isBeside || old.height != height;
}

/// Shows as much of [child] as fits.
class _Bar extends StatelessWidget {
  const _Bar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    // Without this, the effects of buttons would be drawn behind the panel.
    child: Material(type: MaterialType.transparency, child: child),
  );
}

enum _Part { panel, header, board, evaluationBar, controls, engine, moves }

class _BoardLayoutDelegate extends MultiChildLayoutDelegate {
  _BoardLayoutDelegate({
    required this.isBeside,
    required this.controlsHeight,
    required this.minMovesHeight,
    required this.pixelRatio,
  });

  final bool isBeside;
  final double controlsHeight;
  final double minMovesHeight;
  final double pixelRatio;

  @override
  void performLayout(Size size) => isBeside ? _layOutBeside(size) : _layOutBelow(size);

  void _layOutBeside(Size size) {
    const gap = BoardLayout._gap;
    final board = BoardLayout._boardBeside(size);
    final panelWidth = math.min(size.width - gap - board, BoardLayout._maxPanelWidth);
    final left = (size.width - board - gap - panelWidth) / 2;
    final top = (size.height - board) / 2;
    _place(_Part.board, Rect.fromLTWH(left, top, board, board));

    final panel = _place(_Part.panel, Rect.fromLTWH(left + board + gap, top, panelWidth, board));
    final controls = _layOutControls(panelWidth, panel.height);
    final header = _layOutBar(_Part.header, panelWidth, panel.height - (controls ?? 0));
    positionChild(_Part.header, panel.topLeft);
    if (controls != null) {
      positionChild(_Part.controls, Offset(panel.left, panel.bottom - controls));
    }

    final bottom = panel.bottom - (controls ?? 0);
    final engine = _layOutEngine(panelWidth, bottom - panel.top - header);
    if (engine != null) positionChild(_Part.engine, Offset(panel.left, bottom - engine));
    _place(
      _Part.moves,
      Rect.fromLTRB(panel.left, panel.top + header, panel.right, bottom - (engine ?? 0)),
    );
    if (hasChild(_Part.evaluationBar)) {
      const width = BoardLayout._barWidth;
      _place(
        _Part.evaluationBar,
        Rect.fromLTWH(left + board + (gap - width) / 2, top, width, board),
      );
    }
  }

  void _layOutBelow(Size size) {
    final Size(:width, :height) = size;
    // Side by side, the buttons would not fit in a window that is narrower than a board should be.
    final isNarrow = width < BoardLayout._comfortableBoard;
    final placedControls = _layOutControls(width, isNarrow ? 0 : height / 2);
    final controls = placedControls ?? 0;
    final hasHeader = !isNarrow && BoardLayout._hasHeader(size, controls);
    final header = _layOutBar(_Part.header, width, hasHeader ? height / 3 : 0);
    final board = BoardLayout._boardBelow(
      header,
      size,
      controls,
      usualControls: controlsHeight,
      moves: minMovesHeight,
    );
    positionChild(_Part.header, Offset.zero);
    final placed = _place(_Part.board, Rect.fromLTWH((width - board) / 2, header, board, board));
    if (placedControls != null) positionChild(_Part.controls, Offset(0, placed.bottom));
    if (hasChild(_Part.evaluationBar)) {
      final barHeight = math.min(BoardLayout._flatBarHeight, placed.top);
      _place(
        _Part.evaluationBar,
        Rect.fromLTWH(placed.left, placed.top - barHeight, board, barHeight),
      );
    }
    var end = placed.bottom + controls;
    final engine = _layOutEngine(width, height - end);
    if (engine != null) positionChild(_Part.engine, Offset(0, end));
    end += engine ?? 0;
    _place(_Part.moves, Rect.fromLTRB(0, end, width, math.max(end, height)));
  }

  /// Returns how high the controls are, or null if there are none.
  double? _layOutControls(double width, double maxHeight) =>
      hasChild(_Part.controls) ? _layOutBar(_Part.controls, width, maxHeight) : null;

  /// Returns how high the engine's part is, or null if there is none. The moves get what is left of
  /// [room], which should be enough for what they need.
  double? _layOutEngine(double width, double room) {
    if (!hasChild(_Part.engine)) return null;
    final maxHeight = math.max(math.min(room, BoardLayout._minEngineHeight), room - minMovesHeight);
    return _layOutBar(_Part.engine, width, maxHeight);
  }

  /// Returns how high the bar is: what it wants to be, or [maxHeight] if that is less.
  double _layOutBar(_Part part, double width, double maxHeight) {
    // What is not visible gets a width that it can cope with.
    final barWidth = maxHeight > 0 ? width : BoardLayout._minPanelWidth;
    return layoutChild(
      part,
      BoxConstraints(minWidth: barWidth, maxWidth: barWidth, maxHeight: math.max(0, maxHeight)),
    ).height;
  }

  Rect _place(_Part part, Rect area) {
    final placed = Offset(_snap(area.left), _snap(area.top)) & area.size;
    layoutChild(part, BoxConstraints.tight(placed.size));
    positionChild(part, placed.topLeft);
    return placed;
  }

  /// The board has to start on a whole pixel. See [DevicePixels].
  double _snap(double length) => (length * pixelRatio).roundToDouble() / pixelRatio;

  @override
  bool shouldRelayout(_BoardLayoutDelegate old) =>
      old.isBeside != isBeside ||
      old.controlsHeight != controlsHeight ||
      old.minMovesHeight != minMovesHeight ||
      old.pixelRatio != pixelRatio;
}
