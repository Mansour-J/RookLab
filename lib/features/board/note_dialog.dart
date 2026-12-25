import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';

/// Asks what the user thinks of the current move of [game]. Returns null if nothing should change.
Future<({String note, List<int> glyphs})?> showNoteDialog(BuildContext context, Game game) =>
    showDialog(context: context, builder: (_) => _NoteDialog(game));

class _NoteDialog extends StatefulWidget {
  const _NoteDialog(this.game);

  final Game game;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _note = TextEditingController(text: widget.game.current.note);

  MoveNode? get _move => widget.game.moves.lastOrNull;

  /// The other numbers, such as those about the position, stay as they are.
  late final _others = [
    for (final glyph in _move?.glyphs ?? const <int>[])
      if (!moveGlyphs.containsKey(glyph)) glyph,
  ];

  /// There is only one judgement on a move.
  late int? _glyph = _move?.glyphs.where(moveGlyphs.containsKey).firstOrNull;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final move = _move;
    return AlertDialog(
      title: Text(move == null ? l10n.startPosition : move.numberedFigurine),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (move != null) ...[
              // Six would not fit next to each other on a phone.
              for (final glyphs in [moveGlyphs.keys.take(3), moveGlyphs.keys.skip(3)])
                Row(
                  spacing: 8,
                  children: [
                    for (final glyph in glyphs)
                      Expanded(
                        child: ChoiceChip(
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(moveGlyphs[glyph]!, textAlign: TextAlign.center),
                          ),
                          tooltip: glyphName(glyph, l10n),
                          showCheckmark: false,
                          selectedColor: colors.primary,
                          labelStyle: TextStyle(
                            color: _glyph == glyph ? colors.onPrimary : colors.onSurface,
                          ),
                          selected: _glyph == glyph,
                          onSelected: (isSelected) =>
                              setState(() => _glyph = isSelected ? glyph : null),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _note,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: l10n.noteHint),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(context, (
            note: _note.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
            glyphs: [?_glyph, ..._others],
          )),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
