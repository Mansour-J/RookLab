import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/features/scan/picture_view.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Lets the user show where a board is.
class MarkBoard extends StatefulWidget {
  const MarkBoard({
    super.key,
    required this.images,
    required this.first,
    required this.foundNothing,
    required this.onMarked,
    required this.onByHand,
  });

  /// More than one if there are several screens.
  final List<ui.Image> images;

  /// The one of them to begin with.
  final ui.Image first;

  /// Whether there was no board in any of them.
  final bool foundNothing;

  final void Function(ui.Image image, List<Offset> corners) onMarked;

  /// The user sets the pieces up, and the picture is beside them.
  final void Function(ui.Image image, List<Offset> corners) onByHand;

  @override
  State<MarkBoard> createState() => _MarkBoardState();
}

class _MarkBoardState extends State<MarkBoard> {
  late ui.Image _image = widget.first;
  late List<Offset> _corners = BoxInPicture.first(_image);

  void _choose(int index) => setState(() {
    _image = widget.images[index];
    _corners = BoxInPicture.first(_image);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final picture = BoxInPicture(
      image: _image,
      corners: _corners,
      onChanged: (corners) => setState(() => _corners = corners),
    );
    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (widget.images.length > 1)
          ChoiceBar<int>(
            choices: [
              for (final index in widget.images.indexed.map((it) => it.$1))
                (value: index, label: l10n.scanScreenNumber(index + 1), icon: null),
            ],
            selected: widget.images.indexOf(_image),
            onSelected: _choose,
          ),
        if (widget.foundNothing) Text(l10n.scanNothingFound),
        Text(l10n.scanBoxHint),
        FilledButton.icon(
          onPressed: () => widget.onMarked(_image, _corners),
          icon: const Icon(Icons.center_focus_strong),
          label: Text(l10n.scanReadBox),
        ),
        OutlinedButton.icon(
          onPressed: () => widget.onByHand(_image, _corners),
          icon: const Icon(Icons.edit_outlined),
          label: Text(l10n.scanByHand),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final Size(:width, :height) = constraints.biggest;
        return width > height && width >= 600
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 16,
                  children: [
                    Expanded(child: picture),
                    SizedBox(width: 300, child: SingleChildScrollView(child: panel)),
                  ],
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: picture,
                    ),
                  ),
                  ConstrainedBox(
                    // Large text scrolls.
                    constraints: BoxConstraints(maxHeight: height * 0.5),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                      child: panel,
                    ),
                  ),
                ],
              );
      },
    );
  }
}
