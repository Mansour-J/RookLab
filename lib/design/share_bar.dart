import 'package:material_ui/material_ui.dart';

/// The parts of a whole, as a bar. The numbers are always next to it, so it says nothing to screen readers.
class ShareBar extends StatelessWidget {
  const ShareBar(this.parts, {super.key, this.height = 8});

  final List<({int count, Color color})> parts;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: SizedBox(
      height: height,
      child: Row(
        spacing: 2,
        children: [
          for (final (:count, :color) in parts)
            if (count > 0)
              Expanded(
                flex: count,
                child: ColoredBox(color: color, child: const SizedBox.expand()),
              ),
        ],
      ),
    ),
  );
}
