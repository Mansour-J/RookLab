import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_outcome.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_outcome_words.dart';

/// How a game ended on the board.
typedef GameEnd = ({String fen, Move? lastMove});

/// Reads the last position of [pgn]. Null if there is no game in it.
GameEnd? endOf(String pgn) {
  try {
    final game = readGame(pgn).game.toEnd();
    return (fen: game.position.fen, lastMove: game.moves.lastOrNull?.onBoard);
  } on GameTextException {
    return null;
  }
}

/// What a [GameCard] tells about a player.
typedef CardPlayer = ({String name, int? rating});

/// A game in a list: how it ended on the board, against whom, and what came out of it. If it is not known whom the list
/// is about, it has both players.
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.end,
    required this.white,
    required this.black,
    required this.result,
    required this.side,
    required this.details,
    this.spokenDetails,
    this.progress,
    this.isChosen,
    required this.onTap,
    this.onLongPress,
  });

  final GameEnd? end;
  final CardPlayer white;
  final CardPlayer black;

  /// As in PGN.
  final String result;

  /// The side that this list is about, if that is known.
  final Side? side;

  /// Such as the speed, and what the analysis has found.
  final String details;

  /// For screen readers, if the [details] are too short for them.
  final String? spokenDetails;

  /// How far something is that takes a while.
  final double? progress;

  /// Whether it is one of those that the user has chosen. Null while there is nothing to choose.
  final bool? isChosen;

  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  static const _boardSize = 64.0;

  /// With less room than this for larger text, the result gets a line of its own.
  static const _minWidth = 300.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final name = theme.textTheme.titleMedium;
    final outcome = switch (GameOutcome.of(result, side)) {
      final outcome? => _Outcome(outcome.label(l10n), outcome: outcome),
      // Without a side nobody has won or lost, and the result says it all.
      null when side == null && result != '*' => _Outcome(result.replaceAll('1/2', '½')),
      null => null,
    };
    final players = switch (side) {
      Side.white => [black],
      Side.black => [white],
      null => [white, black],
    };
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              for (final (index, (name: player, :rating)) in players.indexed) ...[
                if (index > 0) TextSpan(text: ' – ', style: faint),
                TextSpan(text: player, style: name),
                if (rating != null) TextSpan(text: ' $rating', style: faint),
              ],
            ],
          ),
          maxLines: players.length,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          details,
          semanticsLabel: [
            // The board shows it to everybody else.
            if (side != null) side == Side.white ? l10n.asWhite : l10n.asBlack,
            spokenDetails ?? details,
          ].join(', '),
          style: faint,
        ),
        if (progress case final progress?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ExcludeSemantics(child: LinearProgressIndicator(value: progress)),
          ),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        button: isChosen == null,
        checked: isChosen,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                final isNarrow = constraints.maxWidth < _minWidth * scale;
                return Row(
                  children: [
                    if (isChosen case final isChosen?)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 12),
                        child: ExcludeSemantics(
                          child: Icon(
                            isChosen ? Icons.check_box : Icons.check_box_outline_blank,
                            color: isChosen
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (end case (:final fen, :final lastMove))
                      MiniBoard(
                        fen: fen,
                        lastMove: lastMove,
                        size: _boardSize,
                        orientation: side ?? Side.white,
                      )
                    else
                      const SizedBox.square(dimension: _boardSize),
                    const SizedBox(width: 12),
                    Expanded(
                      child: isNarrow && outcome != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [words, const SizedBox(height: 4), outcome],
                            )
                          : words,
                    ),
                    if (outcome != null && !isNarrow) ...[const SizedBox(width: 12), outcome],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome(this.label, {this.outcome});

  final String label;

  /// Null if it is not known for whom.
  final GameOutcome? outcome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (outcome) {
      GameOutcome.won => theme.colorScheme.goodMove,
      GameOutcome.lost => theme.colorScheme.blunder,
      GameOutcome.drawn || null => theme.colorScheme.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}
