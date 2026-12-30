import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/open_report.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

/// A puzzle from an analysed game: to solve it, and to decide what becomes of it.
class OwnPuzzleScreen extends ConsumerStatefulWidget {
  const OwnPuzzleScreen(this.group, {super.key, required this.id, required this.lane});

  final GameGroup group;

  /// The puzzle to begin with.
  final String id;

  /// Where the user came from, and where the next puzzles are from.
  final PuzzleLane lane;

  @override
  ConsumerState<OwnPuzzleScreen> createState() => _OwnPuzzleScreenState();
}

class _OwnPuzzleScreenState extends ConsumerState<OwnPuzzleScreen> {
  /// What is in the lane when the page opens. The order does not change while the user works on it.
  late final List<String> _ids = () {
    final results = ref.read(trainingProvider).ownPuzzles;
    final puzzles = _ofGroup().having(widget.lane.status);
    bool isLast(OwnPuzzle puzzle) =>
        widget.lane == PuzzleLane.published && (results[puzzle.id] ?? false);
    return [
      for (final puzzle in puzzles)
        if (!isLast(puzzle)) puzzle.id,
      for (final puzzle in puzzles)
        if (isLast(puzzle)) puzzle.id,
    ];
  }();

  late String _id = widget.id;

  /// Goes up with every puzzle, so that the same one can begin again.
  int _round = 0;

  /// The last puzzle that the user has decided about here, as it was before.
  OwnPuzzle? _decided;

  /// Also needed after the page is closed.
  late final _count = ref.read(countProvider);

  List<OwnPuzzle> _ofGroup() =>
      ref
          .read(puzzlePlayersProvider)
          .where((it) => it.group == widget.group)
          .firstOrNull
          ?.puzzles ??
      const [];

  void _close() => context.go(widget.group.laneLocation(widget.lane));

  /// Goes on with the next puzzle of the lane that is still in it, or back if there is none.
  void _next() {
    final open = {for (final puzzle in _ofGroup().having(widget.lane.status)) puzzle.id};
    final next = _ids.skip(_ids.indexOf(_id) + 1).where(open.contains).firstOrNull;
    if (next == null) {
      if (_decided case final before? when before.id == _id) _tell(before);
      return _close();
    }
    setState(() {
      _id = next;
      _round++;
    });
  }

  void _decide(OwnPuzzle puzzle, PuzzleStatus status) {
    ref.read(ownPuzzlesProvider.notifier).decide(puzzle, status);
    _count(Event.puzzleDecide(status));
    _decided = puzzle;
    _next();
  }

  /// Leads back to the puzzle, because the user wants to look at it again.
  void _undo(OwnPuzzle puzzle) {
    ref.read(ownPuzzlesProvider.notifier).decide(puzzle, puzzle.status);
    _count(Event.changeUndo(Item.ownPuzzle));
    setState(() {
      _decided = null;
      _id = puzzle.id;
      _round++;
    });
  }

  /// Without another puzzle to go to, the list says what has happened.
  void _tell(OwnPuzzle before) {
    final l10n = AppLocalizations.of(context);
    final puzzles = ref.read(ownPuzzlesProvider.notifier);
    final now = ref.read(ownPuzzlesProvider).where((it) => it.id == before.id).firstOrNull;
    if (now == null) return;
    showWithUndo(
      context,
      switch (now.status) {
        PuzzleStatus.ready => l10n.puzzleBackInReview,
        PuzzleStatus.published => l10n.puzzlePublished,
        PuzzleStatus.blocked => l10n.puzzleBlocked,
      },
      label: l10n.undo,
      onUndo: () {
        puzzles.decide(before, before.status);
        _count(Event.changeUndo(Item.ownPuzzle));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final puzzle = ref.watch(ownPuzzlesProvider).where((it) => it.id == _id).firstOrNull;
    if (puzzle == null) {
      return TrainingPage(
        title: l10n.ownPuzzles,
        child: TrainingMessage(l10n.puzzleGone, icon: Icons.error_outline),
      );
    }
    final isPublished = puzzle.status == PuzzleStatus.published;
    final decisions = [
      for (final status in PuzzleStatus.values)
        if (status != puzzle.status) status,
    ];
    return CallbackShortcuts(
      bindings: {
        for (final status in decisions)
          if (_keys[status] case final key?) SingleActivator(key): () => _decide(puzzle, status),
      },
      child: Focus(
        autofocus: true,
        child: ExerciseView(
          key: ValueKey(_round),
          exercise: puzzle.start(),
          title: widget.group.title(l10n),
          subtitle: puzzle.gameIn(ref.watch(gameLibraryProvider), l10n),
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // A message at the bottom would be in front of the buttons for the next puzzle.
              if (_decided case final decided?)
                IconButton(
                  onPressed: () => _undo(decided),
                  tooltip: l10n.undo,
                  icon: const Icon(Icons.undo),
                ),
              if (isPublished) _Menu(decisions, onDecided: (status) => _decide(puzzle, status)),
            ],
          ),
          question: l10n.puzzleQuestion(puzzle.side.name),
          detailsOf: (exercise) => [
            if (!isPublished) ...[
              const SizedBox(height: 8),
              _Buttons(decisions, onDecided: (status) => _decide(puzzle, status)),
            ],
            if (exercise.isDone) _Answer(puzzle),
          ],
          seenText: isPublished ? null : l10n.puzzleSeen,
          // To look at it before deciding is no training.
          onFinished: (outcome) {
            final isSolved = outcome.isSolved;
            if (!isPublished) return;
            ref.read(trainingProvider.notifier).finishOwnPuzzle(puzzle.id, isSolved: isSolved);
            _count(Event.exerciseFinish(TrainingKind.ownPuzzle, isSolved: isSolved));
          },
          nextLabel: l10n.nextPuzzle,
          onNext: _next,
          onClose: _close,
        ),
      ),
    );
  }
}

const _keys = {
  PuzzleStatus.published: LogicalKeyboardKey.keyK,
  PuzzleStatus.blocked: LogicalKeyboardKey.keyL,
};

extension on PuzzleStatus {
  /// What the user does to get a puzzle there.
  String action(AppLocalizations l10n) => switch (this) {
    PuzzleStatus.ready => l10n.backToReview,
    PuzzleStatus.published => l10n.publishPuzzle,
    PuzzleStatus.blocked => l10n.blockPuzzle,
  };

  IconData get icon => switch (this) {
    PuzzleStatus.ready => Icons.inbox_outlined,
    PuzzleStatus.published => Icons.check,
    PuzzleStatus.blocked => Icons.block,
  };

  /// Says what comes of it, and which key does it too.
  String? tooltip(AppLocalizations l10n) {
    final about = switch (this) {
      PuzzleStatus.ready => null,
      PuzzleStatus.published => l10n.aboutPublish,
      PuzzleStatus.blocked => l10n.aboutBlock,
    };
    final key = _keys[this]?.keyLabel;
    return about == null || key == null ? null : l10n.withKey(about, key);
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons(this.decisions, {required this.onDecided});

  final List<PuzzleStatus> decisions;
  final ValueChanged<PuzzleStatus> onDecided;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: 8,
      children: [
        for (final status in decisions)
          Tooltip(
            message: status.tooltip(l10n) ?? '',
            child: status == PuzzleStatus.published
                ? FilledButton.tonalIcon(
                    onPressed: () => onDecided(status),
                    icon: Icon(status.icon),
                    label: Text(status.action(l10n)),
                  )
                : TextButton.icon(
                    onPressed: () => onDecided(status),
                    icon: Icon(status.icon),
                    label: Text(status.action(l10n)),
                  ),
          ),
      ],
    );
  }
}

/// What can be done with a puzzle that is published. That is rare, so it does not take room.
class _Menu extends StatelessWidget {
  const _Menu(this.decisions, {required this.onDecided});

  final List<PuzzleStatus> decisions;
  final ValueChanged<PuzzleStatus> onDecided;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<PuzzleStatus>(
      tooltip: l10n.decidePuzzle,
      onSelected: onDecided,
      itemBuilder: (context) => [
        for (final status in decisions)
          PopupMenuItem(
            value: status,
            child: Row(
              children: [Icon(status.icon), const SizedBox(width: 12), Text(status.action(l10n))],
            ),
          ),
      ],
    );
  }
}

/// What was played in the game, what would have been better, and what the puzzle is about.
class _Answer extends ConsumerWidget {
  const _Answer(this.puzzle);

  final OwnPuzzle puzzle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final OwnPuzzle(:played, :best, :origin) = puzzle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        for (final (text, move) in [(l10n.playedInstead, played), (l10n.bestInPuzzle, best)])
          Text(text(move.numberedFigurine), semanticsLabel: text(move.inWords(l10n))),
        const SizedBox(height: 4),
        Text(
          [
            puzzle.difficulty.label(l10n),
            for (final theme in PuzzleTheme.values)
              if (puzzle.themes.contains(theme)) theme.label(l10n),
          ].join(', '),
          style: faint,
        ),
        if (puzzle.isOnlyMove) Text(l10n.onlyWinningMoves, style: faint),
        TextButton(
          // The report opens at the move that was played.
          onPressed: () => ref.read(openReportProvider)(origin.gameId, ply: origin.ply + 1),
          child: Text(l10n.openInReport),
        ),
      ],
    );
  }
}
