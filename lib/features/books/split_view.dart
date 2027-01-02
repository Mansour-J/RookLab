import 'package:material_ui/material_ui.dart';

/// Shows [second] beside [first], with a handle between them. In a window that is higher than wide it is below, and on
/// a phone it is in front.
class SplitView extends StatefulWidget {
  const SplitView({
    super.key,
    required this.first,
    required this.second,
    required this.size,
    required this.onResized,
    required this.label,
  });

  final Widget first;

  /// Null if [first] has all the room.
  final Widget? second;

  /// How much of the room [second] has, from 0 to 1.
  final double size;

  /// Called when the user lets go of the handle.
  final ValueChanged<double> onResized;

  /// What the handle is for.
  final String label;

  /// Whether there is no room for both of them in the window.
  static bool isInFront(BuildContext context) => _axisFor(MediaQuery.sizeOf(context)) == null;

  static Axis? _axisFor(Size size) => switch (size) {
    Size(:final width, :final height) when width >= 2 * _least && width >= height =>
      Axis.horizontal,
    Size(:final width, :final height) when width >= 560 && height >= 2.5 * _least => Axis.vertical,
    _ => null,
  };

  /// What each of them needs.
  static const _least = 320.0;

  @override
  State<SplitView> createState() => _SplitViewState();
}

class _SplitViewState extends State<SplitView> {
  late double _size = widget.size;

  static const _handle = 12.0;

  @override
  void didUpdateWidget(SplitView old) {
    super.didUpdateWidget(old);
    if (old.size != widget.size) _size = widget.size;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final all = constraints.biggest;
      final second = widget.second;
      final axis = SplitView._axisFor(all);
      // The first stays where it is in the tree, whatever the second does. So it does not forget where it was.
      if (second == null || axis == null) {
        return Stack(
          children: [
            Positioned.fill(
              key: const ValueKey('first'),
              child: ExcludeFocus(
                excluding: second != null,
                child: ExcludeSemantics(excluding: second != null, child: widget.first),
              ),
            ),
            if (second != null)
              Positioned.fill(
                key: const ValueKey('second'),
                child: Material(child: second),
              ),
          ],
        );
      }
      final isBeside = axis == Axis.horizontal;
      final room = (isBeside ? all.width : all.height) - _handle;
      final least = SplitView._least / room;
      final size = room * _size.clamp(least, 1 - least);
      void move(double by) => setState(
        () => _size = (_size.clamp(least, 1 - least) - by / room).clamp(least, 1 - least),
      );
      void done([_]) => widget.onResized(_size);
      return Stack(
        children: [
          Positioned(
            key: const ValueKey('first'),
            left: 0,
            top: 0,
            right: isBeside ? size + _handle : 0,
            bottom: isBeside ? 0 : size + _handle,
            child: ExcludeFocus(
              excluding: false,
              child: ExcludeSemantics(excluding: false, child: widget.first),
            ),
          ),
          Positioned(
            key: const ValueKey('handle'),
            left: isBeside ? null : 0,
            right: isBeside ? size : 0,
            top: isBeside ? 0 : null,
            bottom: isBeside ? 0 : size,
            width: isBeside ? _handle : null,
            height: isBeside ? null : _handle,
            child: Semantics(
              slider: true,
              label: widget.label,
              value: _inWords(size / room),
              increasedValue: _inWords((size / room + 0.1).clamp(least, 1 - least)),
              decreasedValue: _inWords((size / room - 0.1).clamp(least, 1 - least)),
              onIncrease: () {
                move(-room / 10);
                done();
              },
              onDecrease: () {
                move(room / 10);
                done();
              },
              child: MouseRegion(
                cursor: isBeside ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onHorizontalDragUpdate: isBeside ? (drag) => move(drag.delta.dx) : null,
                  onHorizontalDragEnd: isBeside ? done : null,
                  onVerticalDragUpdate: isBeside ? null : (drag) => move(drag.delta.dy),
                  onVerticalDragEnd: isBeside ? null : done,
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: const BorderRadius.all(Radius.circular(2)),
                      ),
                      child: SizedBox(width: isBeside ? 4 : 40, height: isBeside ? 40 : 4),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            key: const ValueKey('second'),
            left: isBeside ? null : 0,
            right: 0,
            top: isBeside ? 0 : null,
            bottom: 0,
            width: isBeside ? size : null,
            height: isBeside ? null : size,
            child: Padding(
              padding: isBeside
                  ? const EdgeInsetsDirectional.fromSTEB(0, 8, 8, 8)
                  : const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Material(child: second),
            ),
          ),
        ],
      );
    },
  );

  static String _inWords(double size) => '${(size * 100).round()} %';
}
