import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';

/// Where the parts of a [PictureCard] are.
enum CardShape {
  /// The picture beside the words, and the button below both. For phones.
  small,

  /// Everything beside each other, with the button at the end. As wide as the page.
  row,

  /// The picture beside everything else, with the button at the bottom.
  wide,

  /// The picture above everything else.
  tall,
}

/// A card with a picture, what it is about, and a button that does something about it. None of its shapes has to know
/// how much room there is, so that several cards can be as high as the highest of them.
class PictureCard extends StatelessWidget {
  const PictureCard({
    super.key,
    this.shape = CardShape.small,
    this.picture,
    this.label,
    required this.title,
    this.titleSize = 22,
    this.text,
    this.note,
    this.button,
    this.second,
  });

  final CardShape shape;
  final Widget? picture;

  /// In small letters above the [title].
  final String? label;

  final String title;
  final double titleSize;
  final String? text;

  /// Something that comes after the rest, for whoever wants it.
  final Widget? note;

  final Widget? button;

  /// A button that matters less, beside the other.
  final Widget? second;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.colorScheme.onSurfaceVariant;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label case final label?)
          Text(label, style: theme.textTheme.labelLarge?.copyWith(color: faint)),
        Text(
          title,
          style: shape == CardShape.row
              ? theme.textTheme.headlineSmall
              : theme.textTheme.titleLarge?.copyWith(fontSize: titleSize),
        ),
        if (text case final text?) ...[
          const SizedBox(height: 2),
          Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: faint)),
        ],
      ],
    );
    final buttons = switch ((button, second)) {
      (final button?, final second?) => Row(
        children: [
          Expanded(child: button),
          const SizedBox(width: 8),
          second,
        ],
      ),
      (final only?, null) || (null, final only?) => only,
      _ => null,
    };
    final below = [
      if (buttons != null) ...[const SizedBox(height: 12), buttons],
      if (note case final note?) ...[const SizedBox(height: 12), note],
    ];
    // In a card that is higher than it has to be, the button is at the bottom.
    Widget column(List<Widget> top) => Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: top),
        if (below.isNotEmpty)
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: below),
      ],
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: switch (shape) {
          // Large words need the whole width.
          CardShape.small
              when columnsIn(context, MediaQuery.widthOf(context), minWidth: 120) == 1 =>
            column([
              if (picture case final picture?) ...[
                Align(alignment: AlignmentDirectional.centerStart, child: picture),
                const SizedBox(height: 12),
              ],
              words,
            ]),
          CardShape.small => column([
            Row(
              children: [
                if (picture case final picture?) ...[picture, const SizedBox(width: 16)],
                Expanded(child: words),
              ],
            ),
          ]),
          CardShape.row => Row(
            children: [
              if (picture case final picture?) ...[picture, const SizedBox(width: 20)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    words,
                    if (note case final note?) ...[const SizedBox(height: 12), note],
                  ],
                ),
              ),
              if (buttons != null) ...[
                const SizedBox(width: 20),
                ConstrainedBox(constraints: const BoxConstraints(minWidth: 180), child: buttons),
              ],
            ],
          ),
          CardShape.wide => IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (picture case final picture?) ...[
                  Align(alignment: Alignment.topCenter, child: picture),
                  const SizedBox(width: 20),
                ],
                Expanded(child: column([words])),
              ],
            ),
          ),
          CardShape.tall => column([
            if (picture case final picture?) ...[
              Center(child: picture),
              const SizedBox(height: 16),
            ],
            words,
          ]),
        },
      ),
    );
  }
}
