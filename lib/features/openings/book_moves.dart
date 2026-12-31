import 'package:dartchess/dartchess.dart' show Move, Position;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';

/// What else there is to say about a move, in a few words.
typedef BookNote = ({String text, NoteKind kind});

enum NoteKind {
  /// Nothing is there yet. The only one that has to stand out.
  missing,
  partly,
  done,

  /// Nothing that matters now.
  aside,
}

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
    this.notesHeading = '',
  });

  final Position position;
  final List<PlayedMove> moves;

  /// What to say if there are no moves. The book of the app has its own words for that and for its [source].
  final String? nothing;

  /// Where the numbers are from. Empty to say nothing.
  final String? source;

  /// By the notation of the move. If there are any, they have a column of their own, called [notesHeading].
  final Map<String, BookNote> notes;
  final String notesHeading;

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
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _Columns.of(context, constraints.maxWidth, hasNotes: notes.isNotEmpty);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (total > 0)
              _Headings(columns, notesHeading: notesHeading)
            else
              const SizedBox(height: 4),
            for (final move in moves)
              _MoveRow(
                move,
                columns: columns,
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
      },
    );
  }
}

/// What stands where. The headings and the moves share it, so that one is above the other.
class _Columns {
  const _Columns._({
    required this.move,
    required this.note,
    required this.share,
    required this.isResultBelow,
  });

  factory _Columns.of(BuildContext context, double width, {required bool hasNotes}) {
    final scaler = MediaQuery.textScalerOf(context);
    final (move, share) = (scaler.scale(60), scaler.scale(48));
    final note = hasNotes ? scaler.scale(96) : null;
    return _Columns._(
      move: move,
      note: note,
      share: share,
      isResultBelow: note != null && width - 2 * margin - move - note - share < _minResults,
    );
  }

  static const margin = 16.0;

  /// With less, the parts of the bar could not be told apart.
  static const _minResults = 96.0;

  final double move;

  /// Null without any notes.
  final double? note;
  final double share;

  /// Whether there is no room for the results beside the rest, because the text is large.
  final bool isResultBelow;

  Widget row({required Widget move, Widget? note, required Widget share, required Widget result}) {
    final cells = [
      SizedBox(width: this.move, child: move),
      if (this.note case final width?)
        isResultBelow
            ? Expanded(child: note ?? const SizedBox())
            : SizedBox(width: width, child: note),
      SizedBox(width: this.share, child: share),
    ];
    if (!isResultBelow) {
      return Row(
        children: [
          ...cells,
          Expanded(child: result),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Row(children: cells),
        result,
      ],
    );
  }
}

/// What the numbers below mean. Each row says it to screen readers.
class _Headings extends StatelessWidget {
  const _Headings(this.columns, {required this.notesHeading});

  final _Columns columns;
  final String notesHeading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(_Columns.margin, 8, _Columns.margin, 2),
        child: DefaultTextStyle.merge(
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          child: columns.row(
            move: Text(l10n.moveHeading),
            note: Text(notesHeading, maxLines: 1),
            share: Text(l10n.playedHeading, maxLines: 1),
            result: Text(l10n.resultsHeading),
          ),
        ),
      ),
    );
  }
}

class _MoveRow extends StatelessWidget {
  const _MoveRow(
    this.move, {
    required this.columns,
    required this.node,
    required this.share,
    required this.note,
    required this.onTap,
  });

  final PlayedMove move;
  final _Columns columns;
  final MoveNode node;

  /// The part of all games in which it was played.
  final double share;

  final BookNote? note;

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
        ?note?.text,
      ].join(', '),
      excludeSemantics: true,
      onTap: () => onTap(node.move),
      child: InkWell(
        onTap: () => onTap(node.move),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.hasMouse ? 34 : 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _Columns.margin, vertical: 4),
            child: columns.row(
              move: Text(node.figurine, style: theme.textTheme.titleMedium),
              note: note == null ? null : _Note(note!),
              share: Text(
                games == 0 ? '' : (share < 0.01 ? '<1%' : '${(share * 100).round()}%'),
                style: faint,
              ),
              result: games == 0 ? Text(l10n.rarelyPlayed, style: faint) : _Results(move),
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.note);

  final BookNote note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final small = theme.textTheme.bodySmall;
    final content = switch (note.kind) {
      NoteKind.missing => DecoratedBox(
        decoration: BoxDecoration(
          color: colors.tertiaryContainer,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(
            note.text,
            style: small?.copyWith(color: colors.onTertiaryContainer, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      NoteKind.partly => Text(note.text, style: small),
      NoteKind.done => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(Icons.check, size: 16, color: colors.goodMove),
          Text(note.text, style: small),
        ],
      ),
      NoteKind.aside => Text(note.text, style: small?.copyWith(color: colors.onSurfaceVariant)),
    };
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: content,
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
