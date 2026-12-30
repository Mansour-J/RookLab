import 'dart:async';

import 'package:dartchess/dartchess.dart' show Board, Chess, Move, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chess/premove.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/chessboard/side_tile.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/play/coach.dart';
import 'package:rooklab/features/play/coach_message.dart';
import 'package:rooklab/features/play/game_menu.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/offer_draw_item.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/features/play/play_clock.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_evaluation.dart';
import 'package:rooklab/features/play/play_on_dialog.dart';
import 'package:rooklab/features/play/play_options.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/features/play/play_tabs.dart';
import 'package:rooklab/features/play/player_names.dart';
import 'package:rooklab/features/play/turning.dart';
import 'package:rooklab/insights/explanation.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/analyse_game.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/marks/marks_on_board.dart';
import 'package:rooklab/notation/flowing_moves.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/material_balance.dart';
import 'package:rooklab/notation/move_field.dart';
import 'package:rooklab/notation/move_list.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/notation/position_words.dart';

/// The game: the opponent above the board and the user below it, as at a table. If nobody in particular is
/// the user, White is below, unless the board turns.
class PlayGame extends ConsumerStatefulWidget {
  const PlayGame({super.key});

  @override
  ConsumerState<PlayGame> createState() => _PlayGameState();
}

class _PlayGameState extends ConsumerState<PlayGame> {
  late final PlayController _controller = ref.read(playProvider.notifier);
  late final AppLifecycleListener _lifecycle;
  final _focus = FocusScopeNode(
    debugLabel: 'Play',
    // The Tab key leads on to the navigation, instead of going round in circles here.
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _typedMove = TextEditingController();

  /// Whether this is the screen that the user is on.
  bool _isOpen = false;
  bool _isAppVisible = true;

  /// Whether moves can be typed on a device that has no keyboard of its own.
  bool _hasMoveField = false;

  /// The two change places when the board turns, and take what belongs to them along.
  final _players = {for (final side in Side.values) side: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _tellWatched(isAppVisible: false),
      onShow: () => _tellWatched(isAppVisible: true),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isOpen = TickerMode.valuesOf(context).enabled;
    // The navigation takes the focus away from a screen that it hides, and does not give it back.
    if (_isOpen) _focus.requestFocus();
    _tellWatched();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _focus.dispose();
    _typedMove.dispose();
    super.dispose();
  }

  void _tellWatched({bool? isAppVisible}) {
    _isAppVisible = isAppVisible ?? _isAppVisible;
    // Not while widgets are being built, because it changes the state.
    scheduleMicrotask(() {
      if (mounted) _controller.watch(isWatched: _isOpen && _isAppVisible);
    });
  }

  /// Looking at earlier positions changes nothing about the game.
  MoveSteps _stepsIn(Game game) {
    VoidCallback? look(Game Function(Game game) go, {required bool isPossible}) =>
        isPossible ? () => _controller.look(go) : null;
    return (
      toStart: look((game) => game.toStart(), isPossible: !game.isAtStart),
      back: look((game) => game.back(), isPossible: !game.isAtStart),
      forward: look((game) => game.forward(), isPossible: !game.isAtEnd),
      toEnd: look((game) => game.toEnd(), isPossible: !game.isAtEnd),
    );
  }

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    final game = ref.read(playProvider)?.game;
    if (game == null) return KeyEventResult.ignored;
    final keys = _stepsIn(game).keys(AppLocalizations.of(context));
    if (PageKeys.asksForKeys(event)) {
      unawaited(showPageKeys(context, keys));
      return KeyEventResult.handled;
    }
    // The keys work on the text if there is any.
    if (_typedMove.text.isNotEmpty) return KeyEventResult.ignored;
    return PageKey.press(keys, event) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// Plays [move] in the earlier position that the user looks at, if they are sure.
  Future<void> _playOn(PlayState state, Move move) async {
    if (ref.read(asksToPlayOnProvider) && !await askToPlayOn(context, state)) return;
    _controller.playFrom(state.game.position, move);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(playProvider);
    // Only until the setup takes the place of this.
    if (state == null) return const SizedBox();
    final PlayState(:game, :setup) = state;
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final isPhone = WindowSize.forWidth(width) == WindowSize.compact;
    final canMove = state.isUsersTurn && game.isAtEnd;
    final canPremove = state.canPremove && ref.watch(premovesProvider);
    void playOn(Move move) => unawaited(_playOn(state, move));
    final canType = !state.isBetweenBots;
    final hasField = state.end == null && canType && (context.hasMouse || _hasMoveField);
    final turning = setup.pairing == Pairing.people ? ref.watch(turningProvider) : Turning.nothing;
    final below = turning == Turning.board ? state.facing : setup.below;
    final Help(:hasBar, :hasNumber) = ref.watch(helpProvider).within(setup);
    final step = state.pauseStep;
    final explanation = step == null ? null : Explanation(state.review!);

    void open(MoveNode node) => _controller.look((game) => game.goTo(node));
    Widget player(Side side) => _Player(
      key: _players[side],
      name: setup.nameOf(side, l10n),
      side: side,
      board: game.position.board,
      hasClock: state.times.isNotEmpty,
      hasNumber: hasBar && hasNumber && side != setup.below,
    );
    final user = [
      player(below),
      if (hasField)
        MoveField(
          controller: _typedMove,
          position: state.canPlayOn ? game.position : state.line.position,
          positionFor: canPremove && !state.canPlayOn ? state.line.position.toReadPremove : null,
          problem: switch (null) {
            _ when state.isUsersTurn || state.canPlayOn || canPremove => null,
            _ when state.isPaused => l10n.gamePaused,
            _ => l10n.notYourTurn,
          },
          onMove: (move) {
            if (state.canPlayOn) return playOn(move);
            _controller.look((game) => game.toEnd());
            canPremove ? _controller.premove(move) : _controller.play(move);
          },
          onClose: () => setState(() => _hasMoveField = false),
        ),
    ];
    final actions = state.end != null
        ? const _AfterGame()
        : _Controls(
            onTypeMove: context.hasMouse || !canType
                ? null
                : () => setState(() => _hasMoveField = true),
          );

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: switch (WindowSize.forWidth(shortestSide)) {
            _ when isPhone => EdgeInsets.zero,
            WindowSize.compact => const EdgeInsets.all(8),
            _ => const EdgeInsets.all(24),
          },
          child: FocusScope(
            node: _focus,
            autofocus: true,
            onKeyEvent: _onKeyEvent,
            child: BoardLayout(
              // Whoever sits on the other side of the board can read it.
              header: RotatedBox(
                quarterTurns: turning == Turning.pieces ? 2 : 0,
                child: player(below.opposite),
              ),
              board: BoardView(
                position: game.position,
                lastMove: game.moves.lastOrNull?.onBoard,
                arrow: switch (state.hintStep) {
                  _ when step == PauseStep.best => explanation!.best?.onBoard,
                  _ when !game.isAtEnd => null,
                  HintStep.move => state.hint,
                  _ => state.plannedMove,
                },
                warning: step == PauseStep.answer ? explanation!.answer?.onBoard : null,
                // While the coach points at something, nothing else does.
                marks: step == null && (setup.hasHelp || state.end != null)
                    ? marksOn(
                        context,
                        ref,
                        game,
                        MarkPlace.playing,
                        threatsOf: {
                          for (final side in Side.values)
                            if (setup.playerOf(side) is Opponent) side,
                        },
                        planned: state.plannedMove,
                      )
                    : BoardMarks.none,
                orientation: below,
                facing: turning == Turning.pieces ? state.facing : null,
                borderRadius: BorderRadius.circular(isPhone ? 0 : 4),
                semanticLabel: l10n.boardDescription(
                  game.status.headline(l10n),
                  game.position.board.inWords(l10n),
                ),
                onMove: canMove
                    ? _controller.play
                    : state.canPlayOn
                    ? playOn
                    : null,
                premove: state.premove,
                onPremove: canPremove && game.isAtEnd ? _controller.premove : null,
                onStep: _stepsIn(game).step,
              ),
              controls: Column(children: [...user, actions]),
              controlsBelow: Column(children: user),
              // With the message, which is always there.
              controlsHeight: context.hasMouse && canType ? 180 : 124,
              evaluationBar: hasBar ? PlayEvaluationBar(isAlone: !hasNumber) : null,
              engine: const PlayMessages(),
              moves: MoveList(game: game, onOpen: open),
              movesBelow: isPhone
                  ? PlayTabs(game: game, onOpen: open, actions: actions, isPaused: state.isPaused)
                  : Column(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: FlowingMoves(game: game, onOpen: open),
                          ),
                        ),
                        actions,
                      ],
                    ),
              // On a phone it is on one of the tabs, which get its share of the controls' height.
              hasEngineBelow: !isPhone,
              minMovesHeight: isPhone ? 100 : 108,
            ),
          ),
        ),
      ),
    );
  }
}

class _Player extends StatelessWidget {
  const _Player({
    super.key,
    required this.name,
    required this.side,
    required this.board,
    required this.hasClock,
    required this.hasNumber,
  });

  final String name;
  final Side side;
  final Board board;
  final bool hasClock;

  /// Whether the evaluation is shown here as a number.
  final bool hasNumber;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            SideTile(side: side),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    semanticsLabel: spokenName(name, side, l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(height: 1.2),
                  ),
                  MaterialBalance(board: board, side: side),
                ],
              ),
            ),
            // Large text must not take the room of the name.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    if (hasNumber)
                      const Padding(
                        padding: EdgeInsetsDirectional.only(start: 8, end: 12),
                        child: PlayEvaluationNumber(),
                      ),
                    if (hasClock) PlayClock(key: ValueKey(side), side: side),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls({required this.onTypeMove});

  /// Null where there is always a field for that, and where nobody at the device moves.
  final VoidCallback? onTypeMove;

  /// Ends the game with [end] if the user is sure. It may be over by the time they answer.
  Future<void> _ask(
    BuildContext context,
    String question, {
    String? explanation,
    required String answer,
    required VoidCallback end,
  }) async {
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(question),
        content: explanation == null ? null : Text(explanation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context).keepPlaying),
          ),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(answer)),
        ],
      ),
    );
    if (isSure ?? false) end();
  }

  Future<void> _letOneResign(
    BuildContext context,
    PlayController controller,
    GameSetup setup,
  ) async {
    if (await askWhoResigns(context, setup) case final side?) controller.resign(side);
  }

  Future<void> _explainNoHelp(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      return AlertDialog(
        title: Text(l10n.withoutHelp),
        content: Text(l10n.playingWithoutHelp),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
      );
    },
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(playProvider)!;
    final controller = ref.read(playProvider.notifier);
    final PlayState(:game, :line, :setup, :isBetweenBots) = state;
    final isBetweenPeople = setup.pairing == Pairing.people;
    final hasFeedback = ref.watch(playFeedbackProvider);
    final canClaim =
        state.isUsersTurn &&
        switch (line.status) {
          GameOngoing(:final drawClaims) => drawClaims.isNotEmpty,
          GameOver() => false,
        };

    Widget button(IconData icon, String label, {required bool isOn, required VoidCallback run}) =>
        _Action(icon, label, onPressed: isOn ? run : null);

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Row(
        children: [
          if (state.isPaused) ...[
            // Whoever taps twice must not hit "Take back" where it is when the game goes on.
            _Action(Icons.undo, l10n.takeBack, onPressed: controller.takeBack),
            _Action(Icons.play_arrow, l10n.playOn, onPressed: controller.playOn),
            if (state.pauseStep == PauseStep.best)
              _Action(
                Icons.chevron_right,
                l10n.showYourMove,
                onPressed: () => controller.show(PauseStep.answer),
                width: 2,
              )
            else
              _Action(
                Icons.lightbulb_outline,
                l10n.showBestMove,
                onPressed: () => controller.show(PauseStep.best),
                width: 2,
              ),
          ] else ...[
            button(
              Icons.chevron_left,
              l10n.back,
              isOn: !game.isAtStart,
              run: () => controller.look((game) => game.back()),
            ),
            button(
              Icons.chevron_right,
              l10n.forward,
              isOn: !game.isAtEnd,
              run: () => controller.look((game) => game.forward()),
            ),
            if (isBetweenBots) ...[
              if (state.pace == Pace.running && !state.hasFailed)
                button(Icons.pause, l10n.pausePlaying, isOn: true, run: controller.pauseMatch)
              else
                button(Icons.play_arrow, l10n.goOnPlaying, isOn: true, run: controller.resumeMatch),
              button(Icons.skip_next, l10n.nextMove, isOn: true, run: controller.stepMatch),
            ] else if (setup.hasHelp) ...[
              if (!isBetweenPeople)
                button(
                  Icons.lightbulb_outline,
                  l10n.hint,
                  isOn: state.isUsersTurn && state.hintStep != HintStep.move,
                  run: () => unawaited(controller.giveHint()),
                ),
              button(Icons.undo, l10n.takeBack, isOn: state.canTakeBack, run: controller.takeBack),
            ] else
              _Action(
                Icons.not_interested,
                l10n.withoutHelp,
                onPressed: () => unawaited(_explainNoHelp(context)),
                width: 2,
              ),
          ],
          Expanded(
            child: MenuAnchor(
              menuChildren: [
                if (isBetweenPeople) ...turningItems(context, ref),
                if (isBetweenBots) ...matchItems(context, ref),
                // All of that is about games against the computer.
                if (setup.side != null) ...[
                  if (setup.hasHelp)
                    AsButton(
                      isSelected: hasFeedback,
                      child: MenuItemButton(
                        leadingIcon: Icon(
                          hasFeedback ? Icons.check_box : Icons.check_box_outline_blank,
                        ),
                        onPressed: () =>
                            unawaited(ref.read(playFeedbackProvider.notifier).select(!hasFeedback)),
                        child: Text(l10n.playFeedback),
                      ),
                    ),
                  AsButton(
                    child: MenuItemButton(
                      leadingIcon: const Icon(Icons.tune),
                      onPressed: () => context.go(PlayOptions.path),
                      child: Text(l10n.whilePlaying),
                    ),
                  ),
                ],
                if (onTypeMove case final onTypeMove?)
                  AsButton(
                    child: MenuItemButton(
                      leadingIcon: const Icon(Icons.keyboard_outlined),
                      onPressed: onTypeMove,
                      child: Text(l10n.typeMove),
                    ),
                  ),
                if (!isBetweenBots)
                  AsButton(
                    child: MenuItemButton(
                      leadingIcon: const Icon(Icons.balance),
                      onPressed: canClaim ? controller.claimDraw : null,
                      child: Text(l10n.claimDraw),
                    ),
                  ),
                if (setup.opponent != null)
                  OfferDrawItem(
                    onPressed: () => unawaited(
                      _ask(
                        context,
                        l10n.offerDrawQuestion,
                        answer: l10n.offerDraw,
                        end: () => unawaited(controller.offerDraw()),
                      ),
                    ),
                  ),
                if (isBetweenPeople)
                  AsButton(
                    child: MenuItemButton(
                      leadingIcon: const Icon(Icons.handshake_outlined),
                      onPressed: () => unawaited(
                        _ask(
                          context,
                          l10n.agreeOnDrawQuestion,
                          answer: l10n.agreeOnDraw,
                          end: controller.agreeOnDraw,
                        ),
                      ),
                      child: Text(l10n.agreeOnDraw),
                    ),
                  ),
                if (!isBetweenBots)
                  AsButton(
                    child: MenuItemButton(
                      leadingIcon: const Icon(Icons.flag_outlined),
                      onPressed: () => unawaited(
                        isBetweenPeople
                            ? _letOneResign(context, controller, setup)
                            : _ask(
                                context,
                                l10n.resignQuestion,
                                answer: l10n.resign,
                                end: controller.resign,
                              ),
                      ),
                      child: Text(l10n.resign),
                    ),
                  ),
                AsButton(
                  child: MenuItemButton(
                    leadingIcon: const Icon(Icons.add),
                    // There is not much to lose before that.
                    onPressed: line.moves.length < PlayController.minMovesToKeep
                        ? controller.close
                        : () => unawaited(
                            _ask(
                              context,
                              l10n.newGameQuestion,
                              explanation: l10n.explainNewGame,
                              answer: l10n.newGame,
                              end: controller.close,
                            ),
                          ),
                    child: Text(l10n.newGame),
                  ),
                ),
              ],
              builder: (context, menu, _) => _Action(
                Icons.more_horiz,
                l10n.moreActions,
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                isExpanded: false,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A button with its name below it, as wide as the others beside it.
class _Action extends StatelessWidget {
  const _Action(
    this.icon,
    this.label, {
    required this.onPressed,
    this.tooltip,
    this.isExpanded = true,
    this.isMain = false,
    this.width = 1,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// Says more than the [label], for which there is little room.
  final String? tooltip;

  /// Whether it is what most people want next.
  final bool isMain;

  /// Whether it is directly in the row, and takes its part of that.
  final bool isExpanded;

  /// How many parts of the row it takes.
  final int width;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final button = MergeSemantics(
      child: Tooltip(
        // Also what screen readers say.
        message: tooltip ?? label,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 56),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            foregroundColor: isMain ? colors.onPrimaryContainer : colors.onSurface,
            backgroundColor: isMain ? colors.primaryContainer : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24),
              const SizedBox(height: 2),
              ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: Theme.of(context).textTheme.labelMedium),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return isExpanded ? Expanded(flex: width, child: button) : button;
  }
}

/// What to do when the game is over.
class _AfterGame extends ConsumerWidget {
  const _AfterGame();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final PlayState(:game, :line, :setup) = ref.watch(playProvider)!;
    final controller = ref.read(playProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Row(
        children: [
          // Where they were during the game, because now is when somebody wants to go through it.
          _Action(
            Icons.chevron_left,
            l10n.back,
            onPressed: game.isAtStart ? null : () => controller.look((game) => game.back()),
          ),
          _Action(
            Icons.chevron_right,
            l10n.forward,
            onPressed: game.isAtEnd ? null : () => controller.look((game) => game.forward()),
          ),
          _Action(Icons.add, l10n.newGame, onPressed: controller.close),
          _Action(
            Icons.replay,
            l10n.rematch,
            onPressed: () => controller.start(
              setup.rematch,
              userName: l10n.you,
              // Two people, or two bots, change sides and play the same again.
              from: setup.side == null ? line.start.position : Chess.initial,
            ),
          ),
          if (line.moves.isNotEmpty)
            _Action(
              Icons.grid_on_outlined,
              l10n.destinationBoard,
              tooltip: l10n.openOnBoard,
              onPressed: () => ref.read(openOnBoardProvider)(line, setup.below),
            ),
          if (line.moves.length >= PlayController.minMovesToKeep)
            _Action(
              Icons.query_stats,
              l10n.analyse,
              isMain: true,
              onPressed: () => ref.read(analyseGameProvider)(line.toStart()),
            ),
        ],
      ),
    );
  }
}
