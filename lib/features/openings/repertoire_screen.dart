import 'dart:async';
import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/openings/book_moves.dart';
import 'package:rooklab/features/openings/opening_board.dart';
import 'package:rooklab/features/openings/repertoires_screen.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/notation/position_words.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/training.dart';

/// The position on the page of a repertoire. Each has its own.
final repertoireBoardProvider = NotifierProvider.family<RepertoireBoard, OpeningBoardState, String>(
  RepertoireBoard.new,
);

class RepertoireBoard extends OpeningBoard {
  RepertoireBoard(this._id);

  final String _id;

  @override
  OpeningBoardState build() {
    final repertoire = ref.read(savedRepertoiresProvider.notifier).find(_id)?.repertoire;
    return (
      game: Game(repertoire?.game.start.position ?? Game().position),
      orientation: repertoire?.side ?? Side.white,
    );
  }
}

/// Shows what the user plays in a repertoire, what people answer, and where a reply is missing.
class RepertoireScreen extends ConsumerWidget {
  const RepertoireScreen(this.id, {super.key});

  final String id;

  /// How well [repertoire] is prepared for each reply of the other side.
  static Map<String, String> _notesOn(
    Repertoire repertoire,
    Game game,
    OpeningBook book, {
    required int limit,
    required AppLocalizations l10n,
  }) {
    final reach = repertoire.reachOf(game.moves, book);
    return {
      for (final (:move, :share) in Coverage.repliesIn(book, game.position))
        move.san: () {
          if (reach * share * limit < 1) return l10n.rareReply;
          final percent = Coverage.of(
            repertoire,
            book,
            oneIn: limit,
            from: game.play(game.position.parseSan(move.san)!).position,
            reach: reach * share,
          ).percent;
          return switch (percent) {
            100 => l10n.answered,
            0 => l10n.notAnswered,
            _ => l10n.partlyAnswered(percent),
          };
        }(),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final saved = ref.watch(
      savedRepertoiresProvider.select((all) => all.where((it) => it.id == id).firstOrNull),
    );
    if (saved == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => context.go('/training/repertoire'),
            tooltip: l10n.backToRepertoires,
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: Center(child: Text(l10n.repertoireGone)),
      );
    }
    final state = ref.watch(repertoireBoardProvider(id));
    final (:game, :orientation) = state;
    final controller = ref.read(repertoireBoardProvider(id).notifier);
    final book = ref.watch(openingBookProvider).value;
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;
    final limit = ref.watch(repertoireLimitProvider);
    final isOwnTurn = game.position.turn == saved.repertoire.side;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): controller.back,
        const SingleActivator(LogicalKeyboardKey.arrowRight): controller.forward,
        const SingleActivator(LogicalKeyboardKey.home): controller.toStart,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: switch (WindowSize.forWidth(shortestSide)) {
                _ when fillsWidth => EdgeInsets.zero,
                WindowSize.compact => const EdgeInsets.all(8),
                _ => const EdgeInsets.all(24),
              },
              child: BoardLayout(
                header: _Header(saved, opening: book?.nameOf(game)?.name),
                board: BoardView(
                  position: game.position,
                  lastMove: game.moves.lastOrNull?.onBoard,
                  orientation: orientation,
                  borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
                  semanticLabel: l10n.boardDescription(
                    game.status.headline(l10n),
                    game.position.board.inWords(l10n),
                  ),
                  onMove: game.status is GameOngoing ? controller.play : null,
                ),
                controls: OpeningControls(state, controller, canKeep: false),
                moves: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    _Summary(saved),
                    _Keep(saved, game),
                    if (isOwnTurn) _Answers(saved, game),
                    if (book != null) ...[
                      _Title(isOwnTurn ? l10n.whatOthersPlay : l10n.whatTheyAnswer),
                      BookMoves(
                        position: game.position,
                        moves: book[game.position]?.moves ?? const [],
                        onSelected: controller.play,
                        notes: isOwnTurn
                            ? const {}
                            : _notesOn(saved.repertoire, game, book, limit: limit, l10n: l10n),
                      ),
                    ],
                    const _Limit(),
                  ],
                ),
                minMovesHeight: 180,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}

class _Header extends ConsumerWidget {
  const _Header(this.saved, {required this.opening});

  final SavedRepertoire saved;
  final String? opening;

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final chosen = await showDialog<NameAndSide>(
      context: context,
      builder: (_) => RepertoireDialog(name: saved.name, side: saved.repertoire.side),
    );
    if (chosen != null) {
      ref.read(savedRepertoiresProvider.notifier).rename(saved.id, chosen.name);
    }
  }

  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messages = ScaffoldMessenger.of(context);
    // Not every system allows these in the name of a file.
    final name = saved.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
    try {
      await ref.read(saveFileProvider)('$name.pgn', utf8.encode(writePgn(saved.repertoire.game)));
    } on Exception {
      messages.showSnackBar(SnackBar(content: Text(l10n.saveFailed)));
    }
  }

  void _delete(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(savedRepertoiresProvider.notifier).delete(saved.id);
    showWithUndo(context, l10n.repertoireDeleted, label: l10n.undo, onUndo: restore);
    context.go('/training/repertoire');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.go('/training/repertoire'),
            tooltip: l10n.backToRepertoires,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  saved.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  opening ?? l10n.startPosition,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          MenuAnchor(
            menuChildren: [
              for (final (icon, label, action) in [
                if (saved.repertoire.lines.isNotEmpty)
                  (
                    Icons.school_outlined,
                    l10n.trainFromStart,
                    () => context.go('/training/repertoire/${saved.id}/lines'),
                  ),
                (Icons.save_alt, l10n.saveGame, () => unawaited(_save(context, ref))),
                (
                  Icons.edit_outlined,
                  l10n.renameRepertoire,
                  () => unawaited(_rename(context, ref)),
                ),
                (Icons.delete_outline, l10n.deleteRepertoire, () => _delete(context, ref)),
              ])
                AsButton(
                  child: MenuItemButton(
                    onPressed: action,
                    leadingIcon: Icon(icon),
                    child: Text(label),
                  ),
                ),
            ],
            builder: (context, menu, _) => IconButton(
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              tooltip: '${l10n.moreActions}: ${saved.name}',
              icon: const Icon(Icons.more_vert),
            ),
          ),
        ],
      ),
    );
  }
}

/// How much is covered, the way to the biggest gap, and the training.
class _Summary extends ConsumerWidget {
  const _Summary(this.saved);

  final SavedRepertoire saved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final coverage = ref.watch(coverageProvider(saved.id));
    if (coverage == null) return const SizedBox();
    final hasMoves = saved.repertoire.positions.isNotEmpty;
    final gap = hasMoves ? coverage.gaps.firstOrNull : null;
    final (:due, :unseen, known: _) = ref.watch(trainingProvider).positionsIn(saved.repertoire);
    final toTrain = due.length + unseen.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            hasMoves ? l10n.covered(coverage.percent) : l10n.notCoveredYet,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          ExcludeSemantics(child: LinearProgressIndicator(value: coverage.covered)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (toTrain > 0)
                FilledButton(
                  onPressed: () => context.go('/training/repertoire/${saved.id}/train'),
                  child: Text(l10n.trainRepertoire(toTrain)),
                ),
              if (gap != null) ...[
                OutlinedButton(
                  onPressed: () {
                    var game = Game(saved.repertoire.game.start.position);
                    for (final san in gap.moves) {
                      game = game.play(game.position.parseSan(san)!);
                    }
                    ref
                        .read(repertoireBoardProvider(saved.id).notifier)
                        .open(game, orientation: saved.repertoire.side);
                  },
                  child: Text(l10n.biggestGap),
                ),
                Text(
                  l10n.gapExplained((1 / gap.reach).round()),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else if (hasMoves)
                Text(l10n.noGaps),
            ],
          ),
        ],
      ),
    );
  }
}

/// Adds the moves on the board to the repertoire.
class _Keep extends ConsumerWidget {
  const _Keep(this.saved, this.game);

  final SavedRepertoire saved;
  final Game game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final count = saved.repertoire.countNew(game.moves);
    if (count == 0) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: FilledButton.icon(
        onPressed: () {
          final controller = ref.read(savedRepertoiresProvider.notifier);
          final before = saved.repertoire.game;
          controller.change(saved.id, saved.repertoire.withMoves(game.moves).game);
          showWithUndo(
            context,
            l10n.movesKept,
            label: l10n.undo,
            onUndo: () => controller.change(saved.id, before),
          );
        },
        icon: const Icon(Icons.add),
        label: Text(l10n.keepMoves(count)),
      ),
    );
  }
}

/// What the user plays in the position on the board.
class _Answers extends ConsumerWidget {
  const _Answers(this.saved, this.game);

  final SavedRepertoire saved;
  final Game game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final answers = saved.repertoire.answersTo(game.position);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(l10n.yourMoveHere),
        if (answers.isEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text(l10n.noAnswerHere)),
        for (final answer in answers)
          ListTile(
            title: Text(answer.figurine, semanticsLabel: answer.inWords(l10n)),
            onTap: () => ref.read(repertoireBoardProvider(saved.id).notifier).play(answer.move),
            trailing: IconButton(
              tooltip: l10n.removeMove(answer.inWords(l10n)),
              icon: const Icon(Icons.close),
              onPressed: () {
                final controller = ref.read(savedRepertoiresProvider.notifier);
                final before = saved.repertoire.game;
                controller.change(
                  saved.id,
                  saved.repertoire.without(game.position, answer.move).game,
                );
                showWithUndo(
                  context,
                  l10n.moveRemoved,
                  label: l10n.undo,
                  onUndo: () => controller.change(saved.id, before),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// How rare something has to be, to need no answer.
class _Limit extends ConsumerWidget {
  const _Limit();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final limit = ref.watch(repertoireLimitProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(l10n.prepareFor),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final games in repertoireLimits)
                ChoiceChip(
                  label: Text(l10n.onceIn(games)),
                  selected: games == limit,
                  onSelected: (_) =>
                      unawaited(ref.read(repertoireLimitProvider.notifier).select(games)),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            l10n.prepareForExplained,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
