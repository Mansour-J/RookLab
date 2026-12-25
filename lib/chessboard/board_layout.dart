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
/// │        │ │          │        │          │
/// │        │ ├──────────┤        ├──────────┤
/// │        │ │ controls │        │ controls │
/// └────────┘ └──────────┘        ├──────────┤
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
    required this.controls,
    required this.moves,
  });

  /// Laid out as a square.
  final Widget board;

  /// As high as it wants to be.
  final Widget header;

  /// As high as they want to be.
  final Widget controls;

  /// Gets the height that is left, so it should scroll.
  final Widget moves;

  static const _gap = 24.0;
  static const _minPanelWidth = 320.0;
  static const _maxPanelWidth = 420.0;

  /// Room for one or two moves.
  static const _minMovesHeight = 56.0;

  /// About how high the header and the controls are.
  static const _barHeight = 56.0;

  /// The board does not get smaller than this to make room for the moves.
  static const _comfortableBoard = 240.0;

  /// The board does not get smaller than this to make room for the header.
  static const _minBoard = 160.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final boardBeside = math.min(size.height, size.width - _gap - _minPanelWidth);
      final boardBelow = math.min(size.width, size.height - 2 * _barHeight - _minMovesHeight);
      final isBeside = boardBeside > boardBelow;

      final line = BorderSide(color: Theme.of(context).colorScheme.outlineVariant);
      return CustomMultiChildLayout(
        delegate: _BoardLayoutDelegate(
          isBeside: isBeside,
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
          LayoutId(
            id: _Part.controls,
            child: _Bar(child: controls),
          ),
          LayoutId(
            id: _Part.moves,
            child: ClipRect(
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border(top: line, bottom: isBeside ? line : BorderSide.none),
                ),
                child: Material(type: MaterialType.transparency, child: moves),
              ),
            ),
          ),
        ],
      );
    },
  );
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

enum _Part { panel, header, board, controls, moves }

class _BoardLayoutDelegate extends MultiChildLayoutDelegate {
  _BoardLayoutDelegate({required this.isBeside, required this.pixelRatio});

  final bool isBeside;
  final double pixelRatio;

  @override
  void performLayout(Size size) => isBeside ? _layOutBeside(size) : _layOutBelow(size);

  void _layOutBeside(Size size) {
    const gap = BoardLayout._gap;
    final board = math.min(size.height, size.width - gap - BoardLayout._minPanelWidth);
    final panelWidth = math.min(size.width - gap - board, BoardLayout._maxPanelWidth);
    final left = (size.width - board - gap - panelWidth) / 2;
    final top = (size.height - board) / 2;
    _place(_Part.board, Rect.fromLTWH(left, top, board, board));

    final panel = _place(_Part.panel, Rect.fromLTWH(left + board + gap, top, panelWidth, board));
    final controls = _layOutBar(_Part.controls, panelWidth, panel.height);
    final header = _layOutBar(_Part.header, panelWidth, panel.height - controls);
    positionChild(_Part.header, panel.topLeft);
    positionChild(_Part.controls, Offset(panel.left, panel.bottom - controls));
    _place(
      _Part.moves,
      Rect.fromLTRB(panel.left, panel.top + header, panel.right, panel.bottom - controls),
    );
  }

  void _layOutBelow(Size size) {
    final Size(:width, :height) = size;
    // Side by side, the buttons would not fit in a window that is narrower than a board should be.
    final isNarrow = width < BoardLayout._comfortableBoard;
    final controls = _layOutBar(_Part.controls, width, isNarrow ? 0 : height / 2);
    final hasHeader = height - controls - BoardLayout._barHeight >= BoardLayout._minBoard;
    final header = _layOutBar(_Part.header, width, isNarrow || !hasHeader ? 0 : height / 3);

    final room = height - header;
    // Controls that get higher, for example to explain something, take that from the moves. The board
    // stays as it is.
    final below = math.max(
      controls,
      (room - BoardLayout._comfortableBoard).clamp(
        0,
        BoardLayout._barHeight + BoardLayout._minMovesHeight,
      ),
    );
    final board = math.min(width, room - below);
    positionChild(_Part.header, Offset.zero);
    final placed = _place(_Part.board, Rect.fromLTWH((width - board) / 2, header, board, board));
    positionChild(_Part.controls, Offset(0, placed.bottom));
    final end = placed.bottom + controls;
    _place(_Part.moves, Rect.fromLTRB(0, end, width, math.max(end, height)));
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
      old.isBeside != isBeside || old.pixelRatio != pixelRatio;
}
