import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chess/move_text.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Plays the moves that are typed in it.
///
/// Where there is a keyboard this is always at hand, and has the focus unless something else needs it.
class MoveField extends ConsumerStatefulWidget {
  const MoveField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  ConsumerState<MoveField> createState() => _MoveFieldState();
}

class _MoveFieldState extends ConsumerState<MoveField> {
  /// Why the text in the field was not played.
  String? _problem;

  void _submit() {
    final text = widget.controller.text.trim();
    if (text.isEmpty) return;

    final l10n = AppLocalizations.of(context);
    final game = ref.read(boardControllerProvider).game;
    if (game.status is GameOver) return setState(() => _problem = l10n.gameIsOver);

    switch (readMove(text, game.position)) {
      case []:
        setState(() => _problem = l10n.noSuchMove(text));
      case [final move]:
        ref.read(boardControllerProvider.notifier).play(move);
        _clear();
      case final moves:
        final names = [for (final move in moves) game.position.makeSan(move).$2];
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
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _clear},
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
                      ref.read(boardControllerProvider.notifier).hideMoveField();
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
