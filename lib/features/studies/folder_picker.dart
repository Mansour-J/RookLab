import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/folders.dart';

/// A folder that was chosen. Null is no folder, and not the same as no choice.
typedef ChosenFolder = ({String? id});

/// Lets the user choose a folder, or make a new one. Those [without] are left out, because something cannot be moved into
/// itself. Null if the user does not choose.
Future<ChosenFolder?> showFolderPicker(
  BuildContext context, {
  String? current,
  Set<String> without = const {},
}) => showDialog<ChosenFolder>(
  context: context,
  builder: (_) => _FolderPicker(current: current, without: without),
);

class _FolderPicker extends ConsumerWidget {
  const _FolderPicker({required this.current, required this.without});

  final String? current;
  final Set<String> without;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tree = ref.watch(foldersProvider);
    Widget tile(String? id, String name, int depth) => ListTile(
      contentPadding: EdgeInsetsDirectional.only(start: 16 + 20.0 * depth, end: 16),
      leading: Icon(id == null ? Icons.inbox_outlined : Icons.folder_outlined),
      title: Text(name),
      selected: id == current,
      trailing: id == current ? const Icon(Icons.check) : null,
      onTap: () => Navigator.pop(context, (id: id)),
    );
    List<Widget> below(String? parent, int depth) => [
      for (final folder in tree.below(parent))
        if (!without.contains(folder.id)) ...[
          tile(folder.id, folder.name, depth),
          ...below(folder.id, depth + 1),
        ],
    ];
    return AlertDialog(
      title: Text(l10n.studyMoveTo),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: 400,
        child: ListView(
          shrinkWrap: true,
          children: [tile(null, l10n.studyNoFolder, 0), ...below(null, 0)],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final name = await showNameDialog(
              context,
              title: l10n.studyNewFolder,
              label: l10n.studyFolderName,
            );
            if (name == null || !context.mounted) return;
            Navigator.pop(context, (id: ref.read(foldersProvider.notifier).add(name)));
          },
          child: Text(l10n.studyNewFolder),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
      ],
    );
  }
}

/// Asks for a name. Null if there is none in the end.
Future<String?> showNameDialog(
  BuildContext context, {
  required String title,
  required String label,
  String name = '',
}) async {
  final chosen = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(title: title, label: label, name: name),
  );
  return chosen == null || chosen.trim().isEmpty ? null : chosen.trim();
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.label, required this.name});

  final String title;
  final String label;
  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void done() => Navigator.pop(context, _name.text);
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: TextField(
        controller: _name,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => done(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: done, child: Text(l10n.save)),
      ],
    );
  }
}
