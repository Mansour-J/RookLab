import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/evaluation_bar.dart';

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
typedef CardPlayer = ({String name, int? rating, double? accuracy});

/// A game in a list: how it ended on the board, who played, and what came out of it.
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.end,
    required this.white,
    required this.black,
    required this.result,
    required this.side,
    required this.speed,
    required this.details,
    this.below,
    required this.onTap,
    required this.trailing,
  });

  final GameEnd? end;
  final CardPlayer white;
  final CardPlayer black;

  /// As in PGN.
  final String result;

  /// The side that this list is about, if that is known.
  final Side? side;

  final GameSpeed? speed;

  /// Such as when and where it was played.
  final String details;

  final Widget? below;
  final VoidCallback onTap;
  final Widget trailing;

  static const _boardSize = 80.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final outcome = GameOutcome.of(result, side);
    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 4, 10),
                child: Row(
                  children: [
                    if (end case (:final fen, :final lastMove))
                      MiniBoard(
                        fen: fen,
                        lastMove: lastMove,
                        size: _boardSize,
                        orientation: side ?? Side.white,
                      )
                    else
                      const SizedBox.square(dimension: _boardSize),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Player(white, Side.white, result),
                          const SizedBox(height: 2),
                          _Player(black, Side.black, result),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (outcome != null) _Outcome(outcome),
                              if (speed case final speed?)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(speed.icon, size: 15, color: faint?.color),
                                    const SizedBox(width: 3),
                                    Flexible(child: Text(speed.label(l10n), style: faint)),
                                  ],
                                ),
                              Text(details, style: faint),
                            ],
                          ),
                          ?below,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        trailing,
        const SizedBox(width: 4),
      ],
    );
  }
}

/// A line with the name of a player, what they scored, and how well they played.
class _Player extends StatelessWidget {
  const _Player(this.player, this.side, this.result);

  final CardPlayer player;
  final Side side;
  final String result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (:name, :rating, :accuracy) = player;
    final hasWon = result == (side == Side.white ? '1-0' : '0-1');
    final percent = accuracy?.round().toString();
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: side == Side.white ? EvaluationBar.white : EvaluationBar.black,
            border: Border.all(color: theme.colorScheme.outline),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: hasWon ? FontWeight.w700 : FontWeight.w400,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (rating != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6),
                  child: Text(
                    '$rating',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (percent != null)
          Text(
            l10n.accuracyOf(percent),
            semanticsLabel: l10n.spokenAccuracy(percent),
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.forAccuracy(accuracy!),
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

/// How a game ended for one of the players.
enum GameOutcome {
  won,
  lost,
  drawn;

  /// Null if the game has no result, or it is not known whose game it was.
  static GameOutcome? of(String result, Side? side) => switch ((result, side)) {
    (_, null) => null,
    ('1/2-1/2', _) => drawn,
    ('1-0', Side.white) || ('0-1', Side.black) => won,
    ('1-0', Side.black) || ('0-1', Side.white) => lost,
    _ => null,
  };

  String label(AppLocalizations l10n) => switch (this) {
    won => l10n.outcomeWon,
    lost => l10n.outcomeLost,
    drawn => l10n.outcomeDrawn,
  };
}

class _Outcome extends StatelessWidget {
  const _Outcome(this.outcome);

  final GameOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = switch (outcome) {
      GameOutcome.won => colors.goodMove,
      GameOutcome.lost => colors.blunder,
      GameOutcome.drawn => colors.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
      child: Text(
        outcome.label(AppLocalizations.of(context)),
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

extension GameSpeedWords on GameSpeed {
  String label(AppLocalizations l10n) => switch (this) {
    GameSpeed.bullet => l10n.bullet,
    GameSpeed.blitz => l10n.blitz,
    GameSpeed.rapid => l10n.rapid,
    GameSpeed.classical => l10n.classical,
    GameSpeed.correspondence => l10n.correspondence,
  };

  IconData get icon => switch (this) {
    GameSpeed.bullet => Icons.rocket_launch_outlined,
    GameSpeed.blitz => Icons.bolt,
    GameSpeed.rapid => Icons.timer_outlined,
    GameSpeed.classical => Icons.hourglass_empty,
    GameSpeed.correspondence => Icons.mail_outline,
  };
}
