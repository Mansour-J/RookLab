import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_keys.dart';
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

/// A puzzle from an analysed game: to solve it, and to leave it out if it is no good.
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
  late final List<String> _ids;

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

  @override
  void initState() {
    super.initState();
    // Now, because what is solved first would be the last one later.
    _ids = [
      for (final puzzle
          in widget.lane == PuzzleLane.training
              ? _ofGroup().toTrain(ref.read(trainingProvider).ownPuzzles)
              : _ofGroup().inLane(widget.lane))
        puzzle.id,
    ];
  }

  void _close() => context.go(widget.group.laneLocation(widget.lane));

  /// Goes on with the next puzzle of the lane that is still in it, or back if there is none.
  void _next() {
    final open = {for (final puzzle in _ofGroup().inLane(widget.lane)) puzzle.id};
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
      now.status == PuzzleStatus.blocked ? l10n.puzzleBlocked : l10n.puzzleRestored,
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
    // To look at one that is left out is no training.
    final isTraining = widget.lane == PuzzleLane.training;
    void decide() => _decide(puzzle, isTraining ? PuzzleStatus.blocked : PuzzleStatus.ready);
    final label = isTraining ? l10n.blockPuzzle : l10n.restorePuzzle;
    return ExerciseView(
      key: ValueKey(_round),
      exercise: puzzle.start(),
      title: widget.group.title(l10n),
      subtitle: puzzle.gameIn(ref.watch(gameLibraryProvider), l10n, now: ref.read(clockProvider)()),
      // A message at the bottom would be in front of the buttons for the next puzzle.
      action: switch (_decided) {
        final decided? => IconButton(
          onPressed: () => _undo(decided),
          tooltip: l10n.undo,
          icon: const Icon(Icons.undo),
        ),
        null => null,
      },
      question: l10n.puzzleQuestion(puzzle.side.name),
      detailsOf: (exercise) => [
        if (exercise.isDone) _Answer(puzzle),
        // Before that, nobody knows whether it is any good.
        if (exercise.isDone || !isTraining)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Tooltip(
              message: withKey(context, isTraining ? l10n.aboutBlock : label, _leaveOut),
              child: TextButton.icon(
                onPressed: decide,
                icon: Icon(isTraining ? Icons.block : Icons.settings_backup_restore),
                label: Text(label),
              ),
            ),
          ),
      ],
      seenText: isTraining ? null : l10n.puzzleSeen,
      onFinished: (outcome) {
        final isSolved = outcome.isSolved;
        if (!isTraining) return;
        ref.read(trainingProvider.notifier).finishOwnPuzzle(puzzle.id, isSolved: isSolved);
        _count(Event.exerciseFinish(TrainingKind.ownPuzzle, isSolved: isSolved));
      },
      nextLabel: l10n.nextPuzzle,
      onNext: _next,
      onClose: _close,
      keys: [
        PageKey(const [_leaveOut], label, decide),
      ],
    );
  }
}

const _leaveOut = SingleActivator(LogicalKeyboardKey.keyL, includeRepeats: false);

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
