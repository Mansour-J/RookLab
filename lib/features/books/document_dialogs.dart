import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Asks for one of the [total] pages.
Future<int?> askForPage(BuildContext context, {required int current, required int total}) =>
    showDialog(context: context, builder: (_) => _PageDialog(current, total));

class _PageDialog extends StatefulWidget {
  const _PageDialog(this.current, this.total);

  final int current;
  final int total;

  @override
  State<_PageDialog> createState() => _PageDialogState();
}

class _PageDialogState extends State<_PageDialog> {
  late final _page = TextEditingController(text: '${widget.current}')
    ..selection = TextSelection(baseOffset: 0, extentOffset: '${widget.current}'.length);

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void done() {
      final page = int.tryParse(_page.text);
      Navigator.pop(context, page?.clamp(1, widget.total));
    }

    return AlertDialog(
      title: Text(l10n.documentGoToPage),
      scrollable: true,
      content: TextField(
        controller: _page,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: l10n.documentPageNumber(widget.total)),
        onSubmitted: (_) => done(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: done, child: Text(l10n.documentGo)),
      ],
    );
  }
}

/// Lets the user choose one of the [chapters], and returns its page.
Future<int?> chooseChapter(BuildContext context, List<Chapter> chapters, {required int current}) =>
    showDialog(
      context: context,
      builder: (_) => _Contents(chapters, current: current),
    );

class _Contents extends StatefulWidget {
  const _Contents(this.chapters, {required this.current});

  final List<Chapter> chapters;

  /// The page that is open.
  final int current;

  @override
  State<_Contents> createState() => _ContentsState();
}

class _ContentsState extends State<_Contents> {
  static const _height = 48.0;

  /// The chapter that the user is in.
  late final _open = widget.chapters.lastIndexWhere((it) => it.page <= widget.current);

  late final _scroll = ScrollController(initialScrollOffset: _open < 4 ? 0 : (_open - 3) * _height);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              child: Semantics(
                header: true,
                child: Text(l10n.documentContents, style: theme.textTheme.titleLarge),
              ),
            ),
            Flexible(
              child: ListView.builder(
                controller: _scroll,
                shrinkWrap: true,
                itemCount: widget.chapters.length,
                itemBuilder: (context, index) {
                  final (:title, :page, :depth) = widget.chapters[index];
                  final isOpen = index == _open;
                  return AsButton(
                    isSelected: isOpen,
                    child: InkWell(
                      onTap: () => Navigator.pop(context, page),
                      child: Ink(
                        color: isOpen ? colors.secondaryContainer : null,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: _height),
                          child: Padding(
                            padding: EdgeInsetsDirectional.fromSTEB(
                              24 + 16.0 * depth.clamp(0, 4),
                              8,
                              24,
                              8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    style: depth == 0
                                        ? theme.textTheme.titleSmall
                                        : theme.textTheme.bodyMedium,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Text('$page', style: theme.textTheme.bodySmall),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lets the user write a note. Every change is given to [onChanged] at once, so nothing gets lost.
Future<void> writeNote(
  BuildContext context, {
  required String title,
  required String note,
  required ValueChanged<String> onChanged,
}) => showDialog(
  context: context,
  builder: (_) => _NoteDialog(title: title, note: note, onChanged: onChanged),
);

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.title, required this.note, required this.onChanged});

  final String title;
  final String note;
  final ValueChanged<String> onChanged;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: _note,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l10n.documentNote,
            helperText: l10n.documentNoteSaved,
            alignLabelWithHint: true,
          ),
          onChanged: widget.onChanged,
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
    );
  }
}
