import 'package:dartchess/dartchess.dart' show Move, Position;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';

/// The moves that people played in a position, how often, and how those games ended.
class BookMoves extends StatelessWidget {
  const BookMoves({
    super.key,
    required this.position,
    required this.moves,
    required this.onSelected,
    this.nothing,
    this.source,
    this.notes = const {},
  });

  final Position position;
  final List<PlayedMove> moves;

  /// What to say if there are no moves. The book of the app has its own words for that and for its [source].
  final String? nothing;

  /// Where the numbers are from. Empty to say nothing.
  final String? source;

  /// What else there is to say about some of the moves, by their notation.
  final Map<String, String> notes;
  final ValueChanged<Move> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (moves.isEmpty) {
      return Padding(padding: const EdgeInsets.all(16), child: Text(nothing ?? l10n.outOfBook));
    }
    final total = moves.fold(0, (sum, move) => sum + move.games);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0) const _Headings() else const SizedBox(height: 4),
        for (final move in moves)
          _MoveRow(
            move,
            node: Game(position).play(position.parseSan(move.san)!).moves.single,
            share: total == 0 ? 0 : move.games / total,
            note: notes[move.san],
            onTap: onSelected,
          ),
        if (source ?? l10n.bookSource case final source when source.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(source, style: faint),
          ),
      ],
    );
  }
}

/// What the numbers below mean. Each row says it to screen readers.
class _Headings extends StatelessWidget {
  const _Headings();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
        child: DefaultTextStyle.merge(
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          child: Row(
            children: [
              // As wide as the first two columns.
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(_MoveRow.moveWidth),
                child: Text(l10n.moveHeading),
              ),
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(_MoveRow.shareWidth),
                child: Text(l10n.playedHeading, maxLines: 1),
              ),
              Expanded(child: Text(l10n.resultsHeading)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoveRow extends StatelessWidget {
  const _MoveRow(
    this.move, {
    required this.node,
    required this.share,
    required this.note,
    required this.onTap,
  });

  static const moveWidth = 60.0;
  static const shareWidth = 48.0;

  final PlayedMove move;
  final MoveNode node;

  /// The part of all games in which it was played.
  final double share;

  final String? note;

  final ValueChanged<Move> onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final games = move.games;
    int percent(int part) => (100 * part / games).round();
    final scaler = MediaQuery.textScalerOf(context);

    return Semantics(
      button: true,
      label: [
        if (games == 0)
          l10n.spokenNamedMove(node.inWords(l10n))
        else
          l10n.spokenBookMove(
            node.inWords(l10n),
            games,
            percent(move.white),
            percent(move.draws),
            percent(move.black),
          ),
        ?note,
      ].join(', '),
      excludeSemantics: true,
      onTap: () => onTap(node.move),
      child: InkWell(
        onTap: () => onTap(node.move),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.hasMouse ? 34 : 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: scaler.scale(moveWidth),
                  child: Text(node.figurine, style: theme.textTheme.titleMedium),
                ),
                SizedBox(
                  width: scaler.scale(shareWidth),
                  child: Text(
                    games == 0 ? '' : (share < 0.01 ? '<1%' : '${(share * 100).round()}%'),
                    style: faint,
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (games == 0) Text(l10n.rarelyPlayed, style: faint) else _Results(move),
                      if (note case final note?) Text(note, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How the games ended: White's part, the draws, and Black's part.
class _Results extends StatelessWidget {
  const _Results(this.move);

  final PlayedMove move;

  static const _draws = Color(0xFF6E7775);

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: const BorderRadius.all(Radius.circular(4)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        child: Row(
          children: [
            for (final (part, background, color) in [
              (move.white, EvaluationBar.white, EvaluationBar.black),
              (move.draws, _draws, Colors.white),
              (move.black, EvaluationBar.black, EvaluationBar.white),
            ])
              if (part > 0)
                Expanded(
                  flex: part,
                  child: ColoredBox(
                    color: background,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final percent = '${(100 * part / move.games).round()}%';
                        // The number only if there is room for it.
                        final fits =
                            constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(38);
                        return Text(
                          fits ? percent : '',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: style?.copyWith(color: color, height: 1.6),
                        );
                      },
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
