import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/features/play/coach_message.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/flowing_moves.dart';
import 'package:rooklab/notation/move_list.dart';

/// What is below the board on a phone: how the game stands with the buttons, and the moves on a tab of their own.
/// Together they would leave each other no room there.
class PlayTabs extends StatelessWidget {
  const PlayTabs({
    super.key,
    required this.game,
    required this.onOpen,
    required this.actions,
    required this.isPaused,
  });

  final Game game;
  final void Function(MoveNode node) onOpen;
  final Widget actions;

  /// Whether the game waits for the user. Why it does is on the first tab, so that comes to the front.
  final bool isPaused;

  /// Lower than usual, to leave the room to what is on them. Swiping works too.
  static const _tabHeight = 36.0;

  /// What the messages and the buttons need. Only what is left after that is for the moves.
  static double _heightWithoutMoves(BuildContext context) =>
      64 + MediaQuery.textScalerOf(context).scale(104);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DefaultTabController(
      key: ValueKey(isPaused),
      length: 2,
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            // While a keyboard is open or the game waits, what is on the tab matters more.
            if (constraints.maxHeight >= (isPaused ? 7 : 3) * _tabHeight)
              TabBar(
                tabs: [
                  Tab(text: l10n.gameTab, height: _tabHeight),
                  Tab(text: l10n.movesTab, height: _tabHeight),
                ],
              ),
            Expanded(
              child: TabBarView(
                children: [
                  // With large text there may not be room for all of it. The buttons come first.
                  LayoutBuilder(
                    builder: (context, constraints) => Column(
                      children: [
                        // While the game waits, the explanation needs all of it.
                        if (!isPaused &&
                            game.toEnd().moves.isNotEmpty &&
                            constraints.maxHeight >=
                                FlowingMoves.lineHeight + _heightWithoutMoves(context))
                          SizedBox(
                            height: FlowingMoves.lineHeight,
                            child: FlowingMoves.inOneLine(game: game, onOpen: onOpen),
                          ),
                        const Expanded(child: SingleChildScrollView(child: PlayMessages())),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: constraints.maxHeight),
                          child: SingleChildScrollView(child: actions),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Expanded(
                        child: MoveList(game: game, onOpen: onOpen, isCompact: true),
                      ),
                      if (!game.isAtEnd) const _BackToGame(),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The game does not go on in an earlier position, and the message that says so is on the other tab.
class _BackToGame extends ConsumerWidget {
  const _BackToGame();

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    onPressed: () => ref.read(playProvider.notifier).look((game) => game.toEnd()),
    child: Text(AppLocalizations.of(context).backToGame),
  );
}
