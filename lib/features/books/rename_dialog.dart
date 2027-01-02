import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Asks for a new title of a book. Null if the user keeps the old one.
Future<String?> askForTitle(BuildContext context, String title) async {
  final answer = await showDialog<String>(context: context, builder: (_) => _RenameDialog(title));
  final text = answer?.trim() ?? '';
  return text.isEmpty ? null : text;
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog(this.title);

  final String title;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _title = TextEditingController(text: widget.title);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void done() => Navigator.pop(context, _title.text);
    return AlertDialog(
      title: Text(l10n.renameBook),
      scrollable: true,
      content: TextField(
        controller: _title,
        autofocus: true,
        decoration: InputDecoration(labelText: l10n.bookTitle),
        onSubmitted: (_) => done(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: done, child: Text(l10n.save)),
      ],
    );
  }
}
