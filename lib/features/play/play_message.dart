import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/piece_count.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/features/play/bot_manners.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/move_words.dart';

/// Says how the game stands: whose turn it is, a hint, what a move was worth, or how it ended.
class PlayMessage extends ConsumerWidget {
  const PlayMessage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    // The screen changes when the game is put away.
    final state = ref.watch(playProvider);
    if (state == null) return const SizedBox();
    final controller = ref.read(playProvider.notifier);
    final PlayState(:end, :hint, :line, :setup) = state;
    final help = ref.watch(helpProvider).within(setup);
    // The engine may have judged the move for another reason, such as the evaluation bar.
    final review = help.comments || help.explains ? state.review : null;

    // Whoever the opponent is, Stockfish gives the hints. Two people, or two bots, get none.
    final isMissing = {
      if (setup.side != null) Download.stockfish,
      ...setup.downloads,
    }.any((download) => !ref.watch(isReadyProvider(download)));

    // A version before 1.10.0 may have begun such a game.
    final isImpossible = state.game.start.position.hasTooManyPieces;

    final turn = switch (state.mover) {
      Person() when state.isPremoveIllegal => l10n.premoveIsIllegal,
      Person() when setup.side == null => line.status.headline(l10n),
      Person() => l10n.yourTurn,
      Opponent(:final name) => l10n.opponentThinks(name),
    };
    final headline = review?.headline(l10n);
    // If nobody in particular is the user, that goes for whoever won.
    final isWon = end?.winner != null && end?.winner == (setup.side ?? end?.winner);
    final planned = state.plannedMove as NormalMove?;
    final plan = planned == null ? null : l10n.premoveWaits(planned.figurineIn(line.position));
    final (icon, color, text, detail) = switch (null) {
      _ when end != null => (
        end.winner == null
            ? Icons.balance
            : isWon
            ? Icons.emoji_events
            : Icons.flag,
        isWon ? colors.goodMove : colors.primary,
        _result(l10n, end, setup.side),
        _reason(l10n, end, line.status, setup.side),
      ),
      _ when state.hasFailed && isImpossible => (
        Icons.error,
        colors.error,
        l10n.tooManyPiecesToPlay,
        null,
      ),
      _ when state.hasFailed => (
        isMissing ? Icons.download : Icons.error,
        isMissing ? colors.primary : colors.error,
        isMissing ? l10n.needsDownload : l10n.engineFailed,
        null,
      ),
      _ when !state.game.isAtEnd => (
        Icons.history,
        colors.primary,
        // There is no room for both beside the button, which says that the game is somewhere else.
        state.canPlayOn ? l10n.playOnByMoving : l10n.lookingBack,
        null,
      ),
      _ when state.pace == Pace.paused => (
        Icons.pause,
        colors.primary,
        l10n.matchPaused,
        line.status.headline(l10n),
      ),
      _ when plan != null => (Icons.update, colors.primary, plan, turn),
      _ when state.hintStep == HintStep.waiting => (
        Icons.lightbulb,
        colors.primary,
        l10n.engineIsThinking,
        null,
      ),
      _ when state.hintStep == HintStep.piece => (
        Icons.lightbulb,
        colors.primary,
        _pieceHint(l10n, line.position, hint!),
        l10n.hintForMore,
      ),
      _ when hint != null => (
        Icons.lightbulb,
        colors.primary,
        l10n.hintMove(line.play(hint).moves.last.figurine),
        null,
      ),
      _ when state.draw != null => (
        Icons.handshake_outlined,
        colors.primary,
        switch (state.draw!) {
          DrawTalk.offered => l10n.offersDraw(setup.opponent!.name),
          DrawTalk.asked => l10n.youOfferDraw,
          DrawTalk.tooEarly || DrawTalk.standsBetter => l10n.declinesDraw(setup.opponent!.name),
        },
        switch (state.draw!) {
          DrawTalk.offered => l10n.moveDeclinesDraw,
          // The reasons would tell how the game stands.
          _ when !setup.hasHelp => null,
          DrawTalk.asked => null,
          DrawTalk.tooEarly => l10n.tooEarlyForDraw,
          DrawTalk.standsBetter => l10n.opponentStandsBetter,
        },
      ),
      _ when review != null => (
        review.icon,
        review.color(colors),
        headline!,
        [
          if (review.judgement != null)
            if (_bestOf(review) case final best?) l10n.bestWas(best.figurine),
          turn,
        ].join(' · '),
      ),
      _ => (
        state.isUsersTurn ? Icons.touch_app : Icons.hourglass_empty,
        colors.primary,
        turn,
        switch (line.status) {
          GameOngoing(:final drawClaims) when state.isUsersTurn && drawClaims.isNotEmpty =>
            setup.side == null ? l10n.sideCanClaimDraw(line.position.turn.name) : l10n.canClaimDraw,
          GameOngoing(isCheck: true) => l10n.check,
          _ => null,
        },
      ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: ConstrainedBox(
        // As high as with a second line, so that nothing moves when there is one.
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: ExerciseMessage(
                icon: icon,
                color: color,
                text: text,
                detail: detail,
                semanticLabel: [
                  // A game can be followed without looking.
                  if (state.game.isAtEnd)
                    ?line.moves.lastOrNull?.inWords(l10n)
                  else if (state.canPlayOn)
                    l10n.lookingBack,
                  if (end == null && review != null && identical(text, headline))
                    review.spokenHeadline(l10n)
                  else if (planned != null && identical(text, plan))
                    l10n.spokenPremove(
                      line.position.board.roleAt(planned.from)!.name(l10n),
                      planned.from.name,
                      planned.to.name,
                    )
                  // One move of a bot follows the other, and there is no time for more than that.
                  else if (!state.isBetweenBots || line.isAtStart || !identical(text, turn))
                    text,
                  ?detail,
                ].join('. '),
              ),
            ),
            if (end != null || state.hasFailed && isImpossible)
              const SizedBox()
            else if (state.hasFailed)
              TextButton(
                onPressed: controller.tryAgain,
                child: Text(isMissing ? l10n.download : l10n.tryAgain),
              )
            else if (!state.game.isAtEnd)
              TextButton(
                onPressed: () => controller.look((game) => game.toEnd()),
                child: Text(l10n.backToGame),
              )
            else if (planned != null)
              TextButton(onPressed: () => controller.premove(null), child: Text(l10n.cancel))
            else if (state.draw == DrawTalk.offered && state.hintStep == null)
              TextButton(onPressed: controller.acceptDraw, child: Text(l10n.acceptDraw)),
          ],
        ),
      ),
    );
  }

  static MoveNode? _bestOf(ReviewedMove review) {
    final best = review.before.line.firstOrNull;
    return best == null ? null : Game(review.positionBefore).play(best).moves.single;
  }

  static String _pieceHint(AppLocalizations l10n, Position position, Move hint) {
    final from = (hint as NormalMove).from;
    final piece = switch (position.board.roleAt(from)!) {
      Role.king => l10n.king,
      Role.queen => l10n.queen,
      Role.rook => l10n.rook,
      Role.bishop => l10n.bishop,
      Role.knight => l10n.knight,
      Role.pawn => l10n.pawn,
    };
    return l10n.hintPiece(piece, from.name);
  }

  static String _result(AppLocalizations l10n, GameEnd end, Side? side) => switch (end.winner) {
    null => l10n.draw,
    Side.white when side == null => l10n.whiteWins,
    Side.black when side == null => l10n.blackWins,
    final winner => winner == side ? l10n.youWon : l10n.youLost,
  };

  static String? _reason(AppLocalizations l10n, GameEnd end, GameStatus status, Side? side) =>
      switch (end.reason) {
        EndReason.board => status.details(l10n).firstOrNull?.text,
        EndReason.resignation when side == null => l10n.sideResigned(end.winner!.opposite.name),
        EndReason.resignation when end.winner == side => l10n.opponentResigned,
        EndReason.resignation => l10n.youResigned,
        EndReason.claim => status.details(l10n).lastOrNull?.text,
        EndReason.agreement => l10n.endedByAgreement,
        EndReason.tooLong => l10n.endedTooLong(maxBotMoves),
        EndReason.time when end.winner == null => l10n.timeUpDraw,
        EndReason.time when side == null => l10n.sideTimeUp(end.winner!.opposite.name),
        EndReason.time => end.winner == side ? l10n.opponentTimeUp : l10n.yourTimeUp,
      };
}
