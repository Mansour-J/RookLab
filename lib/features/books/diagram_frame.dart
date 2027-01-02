import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/position_words.dart';

/// A fine line around a diagram on a page, which opens it.
class DiagramFrame extends StatelessWidget {
  const DiagramFrame(this.diagram, {super.key, required this.isOpen, required this.onTap});

  final Diagram diagram;

  /// Whether it is on the board now.
  final bool isOpen;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final Diagram(:note, :isUnsure, :board, :place) = diagram;
    final color = note == null ? colors.primary : colors.tertiary;
    return Tooltip(
      message: note ?? l10n.documentOpenDiagram,
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 600),
      child: AsButton(
        isSelected: isOpen,
        child: Semantics(
          label: [
            l10n.documentDiagramPlace(place.page, place.number),
            board.inWords(l10n),
            ?note,
          ].join('. '),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: _radius,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: _radius,
                  border: Border.all(
                    color: isOpen || note != null ? color : color.withValues(alpha: 0.6),
                    width: isOpen ? 3 : (note == null ? 1.2 : 2),
                  ),
                ),
                child: switch ((note, isUnsure)) {
                  (null, false) => null,
                  (null, true) => _Badge(Icons.question_mark, colors.error, colors.onError),
                  _ => _Badge(Icons.edit_note, colors.tertiary, colors.onTertiary),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _radius = BorderRadius.all(Radius.circular(3));
}

/// Says something about the diagram in its corner.
class _Badge extends StatelessWidget {
  const _Badge(this.icon, this.color, this.onColor);

  final IconData icon;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topRight,
    child: FractionalTranslation(
      translation: const Offset(0.35, -0.35),
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Icon(icon, size: 16, color: onColor),
        ),
      ),
    ),
  );
}
