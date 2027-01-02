import 'package:material_ui/material_ui.dart';

/// A dialog with something to fill in or to choose, below each other, with the same space between them.
///
/// An [AlertDialog] wants to know how wide everything in it would like to be, which a `ChoiceBar` cannot say.
class FormDialog extends StatelessWidget {
  const FormDialog({super.key, required this.title, required this.fields, required this.actions});

  final String title;
  final List<Widget> fields;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            child: Semantics(
              header: true,
              namesRoute: true,
              child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              // The label of a field is above its border.
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: fields,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: 4,
              children: actions,
            ),
          ),
        ],
      ),
    ),
  );
}
