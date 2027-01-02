import 'package:dartchess/dartchess.dart' show Move, Position;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/move_text.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Plays the moves that are typed in it.
///
/// Where there is a keyboard this is always at hand, and has the focus unless something else needs it.
class MoveField extends StatefulWidget {
  const MoveField({
    super.key,
    required this.controller,
    required this.position,
    this.positionFor,
    this.problem,
    required this.onMove,
    required this.onClose,
  });

  final TextEditingController controller;

  /// The position in which the moves are played.
  final Position position;

  /// Where the text is a move, if that is not in [position].
  final Position Function(String text)? positionFor;

  /// Why no move can be played now, or null if one can.
  final String? problem;

  final ValueChanged<Move> onMove;

  /// Called when the user no longer wants to type, on a device where the field is not always there.
  final VoidCallback onClose;

  @override
  State<MoveField> createState() => _MoveFieldState();
}

class _MoveFieldState extends State<MoveField> {
  /// Why the text in the field was not played.
  String? _problem;

  void _submit() {
    final text = widget.controller.text.trim();
    if (text.isEmpty) return;

    final l10n = AppLocalizations.of(context);
    if (widget.problem case final problem?) return setState(() => _problem = problem);

    final position = widget.positionFor?.call(text) ?? widget.position;
    switch (readMove(text, position)) {
      case []:
        setState(() => _problem = l10n.noSuchMove(text));
      case [final move]:
        widget.onMove(move);
        _clear();
      case final moves:
        final names = [for (final move in moves) position.makeSan(move).$2];
        setState(() => _problem = l10n.severalMoves(names.join(', ')));
    }
  }

  void _clear() {
    widget.controller.clear();
    setState(() => _problem = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      // With nothing to clear, the page may do something with this key.
      onKeyEvent: (_, event) {
        final hasNothing = widget.controller.text.isEmpty && _problem == null;
        if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape || hasNothing) {
          return KeyEventResult.ignored;
        }
        _clear();
        return KeyEventResult.handled;
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: TextField(
          controller: widget.controller,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          // Stays ready for the next move, also after a click on the board.
          onEditingComplete: _submit,
          onTapOutside: (_) {},
          onChanged: (_) {
            if (_problem != null) setState(() => _problem = null);
          },
          decoration: InputDecoration(
            hintText: l10n.typeMoveHint,
            errorText: _problem,
            errorMaxLines: 3,
            isDense: context.hasMouse,
            filled: true,
            fillColor: colors.surfaceContainer,
            // The focus is here most of the time, and need not ask for attention.
            border: const OutlineInputBorder(
              borderRadius: AppTheme.controlRadius,
              borderSide: BorderSide.none,
            ),
            suffixIcon: context.hasMouse
                ? null
                : IconButton(
                    onPressed: () {
                      _clear();
                      widget.onClose();
                    },
                    tooltip: l10n.close,
                    // Otherwise it would turn red as well when the move is wrong.
                    color: colors.onSurfaceVariant,
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
      ),
    );
  }
}
