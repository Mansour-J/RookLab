import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/setup/position_draft.dart';

/// Whose turn it is in a position that somebody sets up, and who can still castle.
class SetupOptions extends StatelessWidget {
  const SetupOptions({super.key, required this.draft, required this.onChanged});

  final PositionDraft draft;
  final ValueChanged<PositionDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rooks = draft.castlingRooks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceBar<Side>(
          choices: [
            (value: Side.white, label: l10n.whiteToMove, icon: null),
            (value: Side.black, label: l10n.blackToMove, icon: null),
          ],
          selected: draft.turn,
          onSelected: (turn) => onChanged(draft.withTurn(turn)),
        ),
        if (rooks.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final rook in rooks)
                if (rook.rank == Rank.first ? Side.white : Side.black case final side)
                  _CastlingChip(
                    side: side,
                    isKingside: rook > draft.board.kingOf(side)!,
                    isAllowed: draft.castling.has(rook),
                    onChanged: (isAllowed) =>
                        onChanged(draft.withCastling(rook, isAllowed: isAllowed)),
                  ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Whether a side may still castle to one side.
class _CastlingChip extends StatelessWidget {
  const _CastlingChip({
    required this.side,
    required this.isKingside,
    required this.isAllowed,
    required this.onChanged,
  });

  final Side side;
  final bool isKingside;
  final bool isAllowed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FilterChip(
      label: Text(
        l10n.castlingWith(side.name, isKingside ? 'O-O' : 'O-O-O'),
        semanticsLabel: l10n.spokenCastlingRight(side.name, isKingside ? 'kingside' : 'queenside'),
      ),
      selected: isAllowed,
      onSelected: onChanged,
    );
  }
}
