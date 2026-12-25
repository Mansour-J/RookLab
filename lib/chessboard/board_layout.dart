import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:rooklab/design/device_pixels.dart';

/// Places a board and the panel that belongs to it: side by side when there is width to spare, one
/// above the other when there is not.
///
/// The board takes all the room it can use and the panel gets what is left, but never less than it
/// needs to be useful.
class BoardLayout extends StatelessWidget {
  const BoardLayout({super.key, required this.board, required this.panel});

  /// Laid out as a square.
  final Widget board;

  /// Scrolls if it is taller than the room it gets.
  final Widget panel;

  static const _gap = 24.0;
  static const _minPanelWidth = 300.0;
  static const _maxPanelWidth = 380.0;
  static const _minPanelHeight = 168.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final BoxConstraints(maxWidth: width, maxHeight: height) = constraints;
      final sideBySide = math.min(height, width - _gap - _minPanelWidth);
      final stacked = math.min(width, height - _minPanelHeight);

      if (sideBySide > math.max(0, stacked)) {
        final panelWidth = math.min(width - _gap - sideBySide, _maxPanelWidth);
        final margin = context.wholePixels((width - sideBySide - _gap - panelWidth) / 2);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: margin),
            SizedBox.square(dimension: sideBySide, child: board),
            const SizedBox(width: _gap),
            SizedBox(
              width: panelWidth,
              child: SingleChildScrollView(child: panel),
            ),
          ],
        );
      }
      final size = math.max(0.0, stacked);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(left: context.wholePixels((width - size) / 2)),
            child: SizedBox.square(dimension: size, child: board),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: panel,
            ),
          ),
        ],
      );
    },
  );
}
