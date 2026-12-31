import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/chessboard/wheel_steps.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/books/book_screen.dart';
import 'package:rooklab/features/books/book_settings.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/book_view.dart';
import 'package:rooklab/features/books/books_screen.dart';
import 'package:rooklab/features/books/reader_controller.dart';
import 'package:rooklab/features/books/reading_settings.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/copy_text.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/game_text_words.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/notation/position_words.dart';

/// A game of a book, with a board that follows the text.
class BookReaderScreen extends ConsumerWidget {
  const BookReaderScreen(this.place, {super.key});

  final BookPlace place;

  /// Room for a few lines of text.
  static const _minTextHeight = 200.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(readerProvider(place));
    final length = ref.watch(
      bookShelfProvider.select(
        (books) => books.where((book) => book.id == place.book).firstOrNull?.length,
      ),
    );
    if (state == null || length == null) return const _NoGame();

    final controller = ref.read(readerProvider(place).notifier);
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;
    final steps = controller.stepsIn(state);
    void goToGame(int offset) {
      final number = place.number + offset;
      if (number < 1 || number > length) return;
      context.go(bookLocation(place.book, number));
    }

    final previousGame = place.number > 1 ? () => goToGame(-1) : null;
    final nextGame = place.number < length ? () => goToGame(1) : null;
    final ReaderState(:game, :problem) = state;
    final board = BoardView(
      position: game.position,
      lastMove: switch (game.moves.lastOrNull) {
        final move? when !move.isNullMove => move.onBoard,
        _ => null,
      },
      drawings: game.current.drawings,
      orientation: state.orientation,
      borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
      semanticLabel: l10n.boardDescription(
        game.status.headline(l10n),
        game.position.board.inWords(l10n),
      ),
      onMove: !state.isGuessing || controller.isUsersTurn(state) ? controller.playMove : null,
    );

    final screen = Scaffold(
      body: SafeArea(
        child: Padding(
          padding: switch (WindowSize.forWidth(shortestSide)) {
            _ when fillsWidth => EdgeInsets.zero,
            WindowSize.compact => const EdgeInsets.all(8),
            _ => const EdgeInsets.all(24),
          },
          child: BoardLayout(
            header: _Header(
              place,
              state,
              length: length,
              previousGame: previousGame,
              nextGame: nextGame,
            ),
            board: WheelSteps(
              onStep: steps.step,
              child: state.isGuessing
                  ? board
                  : _PageTurner(
                      onBack: () => steps.back?.call(),
                      onForward: () {
                        // Whoever does that knows how.
                        if (!ref.read(bookTurningExplainedProvider)) _explained(ref);
                        steps.forward?.call();
                      },
                      onStart: () => steps.toStart?.call(),
                      onEnd: () => steps.toEnd?.call(),
                      onPreviousGame: previousGame,
                      onNextGame: nextGame,
                      child: board,
                    ),
            ),
            controls: _Controls(state, controller),
            engine: state.isGuessing
                ? _GuessPanel(place, state)
                : game.isAtStart && !ref.watch(bookTurningExplainedProvider)
                ? const _HowToTurn()
                : game.current.children.length > 1
                ? _Branches(game, onOpen: controller.goTo)
                : null,
            moves: BookView(
              key: ValueKey(place),
              game: game,
              isSoFar: state.isGuessing,
              scale: ref.watch(bookTextSizeProvider).scale,
              onOpen: controller.goTo,
              header: _Title(state),
              footer: _End(game, isShown: !state.isGuessing && problem == null, onNext: nextGame),
            ),
            minMovesHeight: _minTextHeight,
          ),
        ),
      ),
    );
    return PageShortcuts(
      keys: [
        ...steps.keys(l10n),
        PageKey(const [Keys.previousGame], l10n.previousGame, previousGame),
        PageKey(const [Keys.nextGame], l10n.nextGame, nextGame),
        PageKey(const [Keys.flip], l10n.flipBoard, controller.flip),
      ],
      child: screen,
    );
  }
}

void _explained(WidgetRef ref) =>
    unawaited(ref.read(bookTurningExplainedProvider.notifier).select(true));

/// Says once how to turn the pages, because nothing on the board does.
class _HowToTurn extends ConsumerWidget {
  const _HowToTurn();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(
        children: [
          const Icon(Icons.touch_app_outlined),
          const SizedBox(width: 12),
          Expanded(child: Text(l10n.turnPages)),
          TextButton(onPressed: () => _explained(ref), child: Text(l10n.gotIt)),
        ],
      ),
    );
  }
}

class _NoGame extends StatelessWidget {
  const _NoGame();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.bookGone),
            TextButton(onPressed: () => context.go('/books'), child: Text(l10n.backToBooks)),
          ],
        ),
      ),
    );
  }
}

/// Turns the board into two large buttons, as on an e-reader. The same is in the row of buttons and on
/// the keyboard, so screen readers do not need it.
class _PageTurner extends StatelessWidget {
  const _PageTurner({
    required this.onBack,
    required this.onForward,
    required this.onStart,
    required this.onEnd,
    required this.onPreviousGame,
    required this.onNextGame,
    required this.child,
  });

  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onStart;
  final VoidCallback onEnd;
  final VoidCallback? onPreviousGame;
  final VoidCallback? onNextGame;
  final Widget child;

  /// How fast a swipe has to be, in pixels per second.
  static const _swipe = 300.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      bool isLeft(Offset position) => position.dx < constraints.maxWidth / 2;
      return Stack(
        fit: StackFit.expand,
        children: [
          child,
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (tap) => isLeft(tap.localPosition) ? onBack() : onForward(),
            onLongPressStart: (press) => isLeft(press.localPosition) ? onStart() : onEnd(),
            onHorizontalDragEnd: (drag) => switch (drag.primaryVelocity ?? 0) {
              > _swipe => onPreviousGame?.call(),
              < -_swipe => onNextGame?.call(),
              _ => null,
            },
          ),
        ],
      );
    },
  );
}

class _Header extends ConsumerWidget {
  const _Header(
    this.place,
    this.state, {
    required this.length,
    required this.previousGame,
    required this.nextGame,
  });

  final BookPlace place;
  final ReaderState state;
  final int length;
  final VoidCallback? previousGame;
  final VoidCallback? nextGame;

  /// Where there is room for all buttons. Otherwise the star is in the menu.
  static const _minWidthForStar = 400.0;

  /// The board screen knows no null moves. If there was one before this position, only the position goes
  /// there.
  void _openOnBoard(WidgetRef ref) {
    final game = state.game;
    final read = readGame(writePgn(game)).game.goAlong(game.path);
    ref.read(openOnBoardProvider)(
      read.position == game.position ? read : Game(game.position),
      state.orientation,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final controller = ref.read(readerProvider(place).notifier);
    final row = ref.watch(
      bookGamesProvider(place.book).select((games) => games.elementAtOrNull(place.number - 1)),
    );
    final isMarked = row?.isMarked ?? false;
    final hasGame = state.problem == null;
    void mark() => ref
        .read(bookShelfProvider.notifier)
        .setMarked(place.book, place.number, isMarked: !isMarked);
    final markLabel = isMarked ? l10n.unmarkGame : l10n.markGame;
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasStar = constraints.maxWidth >= _minWidthForStar;
        return Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              IconButton(
                onPressed: () => context.go(bookLocation(place.book)),
                tooltip: l10n.backToContents,
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      row?.inWords(l10n).title ?? l10n.gameNumber(place.number),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      l10n.gameNumberOf(place.number, length),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              // Next to the number of the game, which says what they are about.
              IconButton(
                onPressed: previousGame,
                tooltip: withKey(context, l10n.previousGame, Keys.previousGame),
                icon: const Icon(Icons.skip_previous),
              ),
              IconButton(
                onPressed: nextGame,
                tooltip: withKey(context, l10n.nextGame, Keys.nextGame),
                icon: const Icon(Icons.skip_next),
              ),
              if (hasStar)
                IconButton(
                  onPressed: mark,
                  tooltip: markLabel,
                  isSelected: isMarked,
                  icon: const Icon(Icons.star_border),
                  selectedIcon: const Icon(Icons.star),
                ),
              MenuAnchor(
                menuChildren: [
                  for (final (icon, label, action) in [
                    if (!hasStar) (isMarked ? Icons.star : Icons.star_border, markLabel, mark),
                    if (hasGame)
                      state.isGuessing
                          ? (Icons.psychology_alt, l10n.stopGuessing, controller.stopGuessing)
                          : (Icons.psychology_alt, l10n.guessTheMove, controller.guess),
                    (Icons.swap_vert, l10n.flipBoard, controller.flip),
                    (
                      Icons.text_fields,
                      l10n.readingSettings,
                      () => unawaited(showReadingSettings(context)),
                    ),
                    if (hasGame) ...[
                      (Icons.grid_on, l10n.openOnBoard, () => _openOnBoard(ref)),
                      (
                        Icons.copy,
                        l10n.copyGame,
                        () => copyText(context, writePgn(state.game), l10n.gameCopied),
                      ),
                    ],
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
                  tooltip: l10n.moreActions,
                  icon: const Icon(Icons.more_vert),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls(this.state, this.controller);

  final ReaderState state;
  final ReaderController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ReaderState(:game, :isPlaying) = state;
    final hasMoves = !(game.isAtStart && game.isAtEnd);
    final [toStart, back, forward, toEnd] = controller.stepsIn(state).buttons(context);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final button in [
            toStart,
            back,
            IconButton(
              onPressed: isPlaying
                  ? controller.pause
                  : hasMoves
                  ? controller.play
                  : null,
              tooltip: isPlaying ? l10n.pausePlaying : l10n.playThrough,
              icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
            ),
            forward,
            toEnd,
          ])
            Expanded(child: button),
        ],
      ),
    );
  }
}

/// The moves that the book has here.
class _Branches extends StatelessWidget {
  const _Branches(this.game, {required this.onOpen});

  final Game game;
  final ValueChanged<MoveNode> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Row(
        spacing: 8,
        children: [
          for (final (index, move) in game.current.children.indexed) ...[
            if (index == 1) Text(l10n.orPlay),
            ActionChip(
              label: Text(
                '${index == 0 ? move.numberedFigurine : move.figurine}${move.signs}',
                semanticsLabel: move.inFullWords(l10n),
              ),
              onPressed: () => onOpen(move),
            ),
          ],
        ],
      ),
    );
  }
}

/// Asks for the next move, and says how it goes.
class _GuessPanel extends ConsumerWidget {
  const _GuessPanel(this.place, this.state);

  final BookPlace place;
  final ReaderState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    // Whose moves are to be guessed can change meanwhile.
    ref.watch(bookGuessesProvider);
    final controller = ref.read(readerProvider(place).notifier);
    final ReaderState(:game, :guess, :found, :missed) = state;
    final isUsersTurn = controller.isUsersTurn(state);
    final (icon, color, text) = switch (guess) {
      WrongGuess(:final move) => (Icons.cancel, colors.blunder, l10n.wrongGuess(move.figurine)),
      AlsoInBook(:final move) => (
        Icons.check_circle_outline,
        colors.goodMove,
        l10n.alsoInBook(move.figurine),
      ),
      null when game.isAtEnd => (
        Icons.flag,
        colors.primary,
        l10n.guessesFound(found, found + missed),
      ),
      null when isUsersTurn => (
        Icons.search,
        colors.primary,
        l10n.findBookMove(game.position.turn == Side.white ? 'white' : 'black'),
      ),
      null => (Icons.hourglass_empty, colors.onSurfaceVariant, l10n.otherSideMoves),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(child: Semantics(liveRegion: true, container: true, child: Text(text))),
          game.isAtEnd
              ? TextButton(onPressed: controller.stopGuessing, child: Text(l10n.close))
              : TextButton(
                  onPressed: isUsersTurn ? controller.showMove : null,
                  child: Text(l10n.showMove),
                ),
        ],
      ),
    );
  }
}

/// Who played, where and when, and what could not be read.
class _Title extends StatelessWidget {
  const _Title(this.state);

  final ReaderState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tags = state.game.tags;
    final players = tags.players;
    final occasion = tags.occasion(l10n);
    final details = [
      for (final name in const ['Opening', 'ECO', 'Annotator', 'Site'])
        if (tags[name] case final value? when value.isNotEmpty && value != '?') value,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (players != null) Text(players, style: theme.textTheme.titleMedium),
          if (occasion != null) Text(occasion, style: theme.textTheme.bodyMedium),
          if (details.isNotEmpty)
            Text(
              details,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          if (state.problem case final problem?)
            Notice.error(l10n.bookGameProblem(problem.explain(l10n))),
          if (state.firstIllegalMove case final move?) Notice.warning(l10n.bookGameStops(move)),
          if (state.shortenedVariations > 0)
            Notice.warning(l10n.shortenedVariations(state.shortenedVariations)),
        ],
      ),
    );
  }
}

/// The result, and the way to the next game.
class _End extends StatelessWidget {
  const _End(this.game, {required this.isShown, required this.onNext});

  final Game game;

  /// Whoever has to find the moves should not know how it ends.
  final bool isShown;

  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        children: [
          if (isShown && game.result != '*')
            Text(
              game.result.replaceAll('1/2', '½').replaceAll('-', '–'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          if (onNext != null) TextButton(onPressed: onNext, child: Text(l10n.nextGame)),
        ],
      ),
    );
  }
}
