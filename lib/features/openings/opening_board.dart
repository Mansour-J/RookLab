import 'dart:async';

import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/features/openings/add_to_repertoire.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/find_games.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/training.dart';

/// The moves up to a position in an opening, and the side that the board is seen from.
typedef OpeningBoardState = ({Game game, Side orientation});

/// A board on which the user goes through openings.
class OpeningBoard extends Notifier<OpeningBoardState> {
  @override
  OpeningBoardState build() => (game: Game(), orientation: Side.white);

  void open(Game game, {Side? orientation}) =>
      state = (game: game, orientation: orientation ?? state.orientation);

  void play(Move move) => open(state.game.play(move));
  void back() => open(state.game.back());
  void forward() => open(state.game.forward());
  void toStart() => open(state.game.toStart());
  void flip() => open(state.game, orientation: state.orientation.opposite);
}

void _learn(BuildContext context, WidgetRef ref, OpeningLine line, LearnWay way) {
  ref.read(trainingProvider.notifier).addOpening(line);
  ref.read(countProvider)(Event.openingLearn(way));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).openingAdded)));
}

/// Adds the line on the board to those that the user is learning.
class LearnAs extends ConsumerWidget {
  const LearnAs(this.game, {super.key});

  final Game game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sides = [
      (OpeningLine.of(game, Side.white), l10n.white, l10n.trainAsWhite),
      (OpeningLine.of(game, Side.black), l10n.black, l10n.trainAsBlack),
    ];
    if (sides.every((it) => it.$1 == null)) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        spacing: 8,
        children: [
          Expanded(child: Text(l10n.learnLineAs)),
          for (final (line, label, words) in sides)
            FilledButton.tonal(
              onPressed: line == null ? null : () => _learn(context, ref, line, LearnWay.button),
              child: Text(label, semanticsLabel: words),
            ),
        ],
      ),
    );
  }
}

class OpeningControls extends ConsumerWidget {
  const OpeningControls(this.state, this.controller, {super.key, this.group, this.canKeep = true});

  final OpeningBoardState state;
  final OpeningBoard controller;

  /// Whose games "find in games" is about. Null for all that the user keeps.
  final GameGroup? group;

  /// Whether the moves can be added to a repertoire here.
  final bool canKeep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (:game, :orientation) = state;
    final Game(:isAtStart, :isAtEnd) = game;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final (icon, label, action) in [
            (Icons.first_page, l10n.firstPosition, isAtStart ? null : controller.toStart),
            (Icons.chevron_left, l10n.previousMove, isAtStart ? null : controller.back),
            (Icons.chevron_right, l10n.nextMove, isAtEnd ? null : controller.forward),
            (Icons.swap_vert, l10n.flipBoard, controller.flip),
          ])
            Expanded(
              child: IconButton(onPressed: action, tooltip: label, icon: Icon(icon)),
            ),
          Expanded(
            child: MenuAnchor(
              menuChildren: [
                for (final (line, label) in [
                  (OpeningLine.of(game, Side.white), l10n.trainAsWhite),
                  (OpeningLine.of(game, Side.black), l10n.trainAsBlack),
                ])
                  AsButton(
                    child: MenuItemButton(
                      onPressed: line == null
                          ? null
                          : () => _learn(context, ref, line, LearnWay.menu),
                      leadingIcon: const Icon(Icons.school_outlined),
                      child: Text(label),
                    ),
                  ),
                if (canKeep)
                  AsButton(
                    child: MenuItemButton(
                      onPressed: isAtStart
                          ? null
                          : () => unawaited(addToRepertoire(context, ref, game, orientation)),
                      leadingIcon: const Icon(Icons.checklist),
                      child: Text(l10n.addToRepertoire),
                    ),
                  ),
                AsButton(
                  child: MenuItemButton(
                    onPressed: () => ref.read(openOnBoardProvider)(game, orientation),
                    leadingIcon: const Icon(Icons.grid_on),
                    child: Text(l10n.openOnBoard),
                  ),
                ),
                AsButton(
                  child: MenuItemButton(
                    onPressed: () => ref.read(findGamesProvider)(game.position, group: group),
                    leadingIcon: const Icon(Icons.manage_search),
                    child: Text(l10n.findInGames),
                  ),
                ),
              ],
              builder: (context, menu, _) => IconButton(
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                tooltip: l10n.moreActions,
                icon: const Icon(Icons.more_vert),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
