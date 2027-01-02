import 'package:dartchess/dartchess.dart' show Board, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/side_tile.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/piece_count.dart';
import 'package:rooklab/features/board/board_command.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_controls.dart';
import 'package:rooklab/features/board/board_threat.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/threat.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/material_balance.dart';
import 'package:rooklab/notation/move_words.dart';

/// The way back, the state of the game, and what can be done with it as a whole.
class BoardHeader extends ConsumerWidget {
  const BoardHeader({super.key, required this.onBack, this.isBeside = false});

  final VoidCallback onBack;

  /// Whether the board is beside another page, and [onBack] closes it.
  final bool isBeside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final game = ref.watch(boardControllerProvider.select((state) => state.game));
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth - 2 * _margin;
        // So wide is what says whose turn it is, on one line.
        final words = MediaQuery.textScalerOf(context).scale(112);
        final besideButtons = width - 4 * _button - _gap;
        final hasOwnLine = isBeside && besideButtons < words;
        final room = hasOwnLine ? width - 2 * _inset : besideButtons;
        final status = _Status(game: game, hasSign: !isBeside || room - _Status.signWidth >= words);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: _margin, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: onBack,
                    tooltip: isBeside ? l10n.close : l10n.leaveBoard,
                    icon: Icon(isBeside ? Icons.close : Icons.arrow_back),
                  ),
                  const SizedBox(width: _gap),
                  Expanded(child: hasOwnLine ? const SizedBox() : status),
                  const BoardCommandButton(BoardCommand.undo),
                  const BoardCommandButton(BoardCommand.redo),
                  // The buttons for the moves are as wide as this.
                  _Menu(hasFlip: !BoardControls.hasFlip(context, constraints.maxWidth)),
                ],
              ),
              if (hasOwnLine)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _inset),
                  child: status,
                ),
            ],
          ),
        );
      },
    );
  }

  static const _margin = 4.0;
  static const _button = 48.0;
  static const _gap = 4.0;

  /// So that the words are below the icon of the first button, and not below its edge.
  static const _inset = 12.0;
}

class _Status extends ConsumerWidget {
  const _Status({required this.game, required this.hasSign});

  final Game game;

  /// Whether there is room for the sign of the side to move. The words say that too.
  final bool hasSign;

  static const _gap = 12.0;
  static const signWidth = SideTile.size + _gap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final threat = ref.watch(boardThreatProvider).move;
    final Game(:status, :moves) = game;
    final lastMove = moves.lastOrNull;
    final headline = status.headline(l10n);
    final details = status.details(l10n);

    // The move itself already tells about these.
    final toldByMove = lastMove == null ? const <String>{} : {l10n.check, l10n.endingCheckmate};

    return Semantics(
      container: true,
      // Read out whenever it changes, so that a move is confirmed without looking.
      liveRegion: true,
      label: [
        ?lastMove?.inWords(l10n),
        headline,
        for (final (:text, :explanation) in details)
          if (!toldByMove.contains(text)) ...[text, ?explanation],
        if (threat != null) l10n.threatIs(threat.inWords(l10n)),
      ].join('. '),
      excludeSemantics: true,
      child: Row(
        children: [
          if (hasSign) ...[
            SideTile(
              side: switch (status) {
                GameOngoing(:final turn) => turn,
                GameOver(:final winner) => winner,
              },
            ),
            const SizedBox(width: _gap),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(headline, style: theme.textTheme.titleMedium),
                for (final detail in details) _Detail(detail),
                if (details.isEmpty) _Material(game.position.board),
                const _ThreatText(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What the other side is up to, if the user wants to know.
class _ThreatText extends ConsumerWidget {
  const _ThreatText();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(showsThreatProvider)) return const SizedBox();
    // Nobody has looked for one there.
    final hasTooManyPieces = ref.watch(
      boardControllerProvider.select((state) => state.game.position.hasTooManyPieces),
    );
    if (hasTooManyPieces) return const SizedBox();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final Threat(:move, :isLooking, :hasFailed) = ref.watch(boardThreatProvider);
    final text = switch (move) {
      _ when hasFailed =>
        ref.watch(isReadyProvider(Download.stockfish)) ? l10n.engineFailed : l10n.needsStockfish,
      final move? => l10n.threatIs(move.figurine),
      _ => isLooking ? l10n.lookingForThreat : l10n.noThreat,
    };
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: move == null ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.blunder,
      ),
    );
  }
}

/// Which side has more, and of what.
class _Material extends StatelessWidget {
  const _Material(this.board);

  final Board board;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        for (final (side, name) in [(Side.white, l10n.white), (Side.black, l10n.black)])
          if (board.surplusOf(side).isNotEmpty)
            Flexible(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: MaterialBalance(board: board, side: side, name: name, maxLines: 4),
              ),
            ),
      ],
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail(this.detail);

  final StatusDetail detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final text = Text(detail.text, style: theme.textTheme.bodyMedium?.copyWith(color: color));
    final explanation = detail.explanation;
    if (explanation == null) return text;
    return Tooltip(
      message: explanation,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 6),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: text),
          const SizedBox(width: 4),
          Icon(Icons.info_outline, size: 16, color: color),
        ],
      ),
    );
  }
}

/// What is needed less often.
class _Menu extends ConsumerWidget {
  const _Menu({required this.hasFlip});

  /// Whether there is no other place for turning the board.
  final bool hasFlip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(boardControllerProvider);
    final platform = Theme.of(context).platform;
    final direction = Directionality.of(context);

    Widget item(BoardCommand command, {required bool isOn}) => AsButton(
      isSelected: isOn ? true : null,
      child: MenuItemButton(
        onPressed: () => command.run(context, ref),
        leadingIcon: Icon(command.icon),
        trailingIcon: isOn ? const Icon(Icons.check) : null,
        shortcut: context.hasMouse ? command.keysOn(platform).firstOrNull : null,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: Text(command.label(l10n)),
        ),
      ),
    );
    final hasActions = !BoardControls.hasActions(context);
    final on = {
      if (ref.watch(showsThreatProvider)) BoardCommand.threat,
      if (state.pen != null) BoardCommand.draw,
    };
    final groups = [
      [
        if (hasFlip) BoardCommand.flip,
        BoardCommand.newGame,
        BoardCommand.newChess960,
        BoardCommand.load,
        BoardCommand.editPosition,
        if (hasActions) BoardCommand.analyse,
        BoardCommand.threat,
        BoardCommand.marks,
        BoardCommand.findGames,
      ],
      [if (ref.watch(boardStudyProvider) == null) BoardCommand.keepStudy, BoardCommand.solution],
      [BoardCommand.copyGame, BoardCommand.copyPosition, BoardCommand.share, BoardCommand.sheet],
      [BoardCommand.annotate, if (hasActions) BoardCommand.draw],
      [BoardCommand.makeMainLine, BoardCommand.delete],
      // With a mouse there is a keyboard, and the field for typing moves is always there.
      [context.hasMouse ? BoardCommand.showKeys : BoardCommand.typeMove],
    ];
    final items = <Widget>[];
    for (final group in groups) {
      // What can do nothing now is only in the way of the rest.
      final possible = group.where((command) => command.isPossible(state));
      if (possible.isEmpty) continue;
      if (items.isNotEmpty) items.add(const Divider());
      items.addAll([for (final command in possible) item(command, isOn: on.contains(command))]);
    }

    // A menu opens in the reading direction, but the button is at the end of the line. Only the menu as
    // a whole is to open the other way, not what is in it.
    Widget inReadingDirection(Widget child) =>
        Directionality(textDirection: direction, child: child);
    return Directionality(
      textDirection: switch (direction) {
        TextDirection.ltr => TextDirection.rtl,
        TextDirection.rtl => TextDirection.ltr,
      },
      child: MenuAnchor(
        menuChildren: [for (final item in items) inReadingDirection(item)],
        builder: (context, menu, _) => inReadingDirection(
          IconButton(
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            tooltip: l10n.moreActions,
            icon: const Icon(Icons.more_vert),
          ),
        ),
      ),
    );
  }
}
