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
/// The board takes all the room it can use, as long as the rest can do its work.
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

  /// About how high the header and the controls are together.
  static const _barsHeight = 112.0;

  /// In a window smaller than this there is only a board.
  static const _minSizeForMore = 240.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final beside = math.min(size.height, size.width - _gap - _minPanelWidth);
      final below = math.min(size.width, size.height - _barsHeight - _minMovesHeight);
      final arrangement = switch (null) {
        _ when size.shortestSide < _minSizeForMore => _Arrangement.boardOnly,
        _ when beside > below => _Arrangement.beside,
        _ => _Arrangement.below,
      };

      Widget part(_Part id, Widget child) => LayoutId(
        id: id,
        // Without this, the effects of buttons would be drawn behind the panel.
        child: Material(type: MaterialType.transparency, child: child),
      );
      final line = BorderSide(color: Theme.of(context).colorScheme.outlineVariant);
      return CustomMultiChildLayout(
        delegate: _BoardLayoutDelegate(arrangement, MediaQuery.devicePixelRatioOf(context)),
        children: [
          if (arrangement == _Arrangement.beside)
            LayoutId(
              id: _Part.panel,
              child: const Card(child: SizedBox.expand()),
            ),
          if (arrangement != _Arrangement.boardOnly) ...[
            part(_Part.header, header),
            part(
              _Part.moves,
              DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border(
                    top: line,
                    bottom: arrangement == _Arrangement.beside ? line : BorderSide.none,
                  ),
                ),
                child: moves,
              ),
            ),
            part(_Part.controls, controls),
          ],
          LayoutId(id: _Part.board, child: board),
        ],
      );
    },
  );
}

enum _Arrangement { boardOnly, beside, below }

enum _Part { panel, header, moves, controls, board }

class _BoardLayoutDelegate extends MultiChildLayoutDelegate {
  _BoardLayoutDelegate(this.arrangement, this.pixelRatio);

  final _Arrangement arrangement;
  final double pixelRatio;

  /// The board has to start on a whole pixel. See [DevicePixels].
  double _snap(double length) => (length * pixelRatio).floorToDouble() / pixelRatio;

  @override
  void performLayout(Size size) {
    switch (arrangement) {
      case _Arrangement.boardOnly:
        _placeBoard(size.shortestSide, Offset.zero & size);
      case _Arrangement.beside:
        _layOutBeside(size);
      case _Arrangement.below:
        _layOutBelow(size);
    }
  }

  void _layOutBeside(Size size) {
    const gap = BoardLayout._gap;
    final board = math.min(size.height, size.width - gap - BoardLayout._minPanelWidth);
    final panelWidth = math.min(size.width - gap - board, BoardLayout._maxPanelWidth);
    final left = _snap((size.width - board - gap - panelWidth) / 2);
    final top = _snap((size.height - board) / 2);
    _placeBoard(board, Rect.fromLTWH(left, top, board, board));

    final panel = Rect.fromLTWH(left + board + gap, top, panelWidth, board);
    layoutChild(_Part.panel, BoxConstraints.tight(panel.size));
    positionChild(_Part.panel, panel.topLeft);

    final width = BoxConstraints(
      minWidth: panelWidth,
      maxWidth: panelWidth,
      maxHeight: panel.height / 2,
    );
    final header = layoutChild(_Part.header, width).height;
    final controls = layoutChild(_Part.controls, width).height;
    positionChild(_Part.header, panel.topLeft);
    positionChild(_Part.controls, Offset(panel.left, panel.bottom - controls));
    _placeMoves(
      Rect.fromLTRB(panel.left, panel.top + header, panel.right, panel.bottom - controls),
    );
  }

  void _layOutBelow(Size size) {
    final width = BoxConstraints(
      minWidth: size.width,
      maxWidth: size.width,
      maxHeight: size.height / 3,
    );
    final header = layoutChild(_Part.header, width).height;
    final controls = layoutChild(_Part.controls, width).height;
    final room = size.height - header - controls - BoardLayout._minMovesHeight;
    final board = math.max(0.0, math.min(size.width, room));

    positionChild(_Part.header, Offset.zero);
    final top = -_snap(-header);
    _placeBoard(board, Rect.fromLTWH(0, top, size.width, board));
    positionChild(_Part.controls, Offset(0, top + board));
    _placeMoves(Rect.fromLTRB(0, top + board + controls, size.width, size.height));
  }

  void _placeBoard(double board, Rect room) {
    layoutChild(_Part.board, BoxConstraints.tight(Size.square(board)));
    positionChild(
      _Part.board,
      room.topLeft + Offset(_snap((room.width - board) / 2), _snap((room.height - board) / 2)),
    );
  }

  void _placeMoves(Rect room) {
    layoutChild(_Part.moves, BoxConstraints.tight(Size(room.width, math.max(0, room.height))));
    positionChild(_Part.moves, room.topLeft);
  }

  @override
  bool shouldRelayout(_BoardLayoutDelegate old) =>
      old.arrangement != arrangement || old.pixelRatio != pixelRatio;
}
