import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/chessboard/board_sign.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_finder.dart';
import 'package:rooklab/marks/mark_look.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/marks/threat.dart';
import 'package:rooklab/notation/move_words.dart';

/// What to draw on a board that shows [game], as far as the user wants to see it in this [place]. For the
/// build method of whatever shows the board.
///
/// What the side would do that is not to move is only shown for [threatsOf]. For somebody who plays, their own
/// threats would be hints. With [isInFront], the engine looks for the best move before it does anything else.
///
/// A [planned] move of the user is drawn on the same board, so it gets its squares for itself. It is played as
/// soon as it can be, which is too soon to say anything about threats.
BoardMarks marksOn(
  BuildContext context,
  WidgetRef ref,
  Game game,
  MarkPlace place, {
  Set<Side> threatsOf = const {Side.white, Side.black},
  Move? planned,
  bool isInFront = false,
}) {
  if (game.status is GameOver) return BoardMarks.none;
  final position = game.position;
  final marks = ref.watch(
    _boardMarksProvider((
      position: position,
      place: place,
      hasThreats: planned == null && threatsOf.contains(position.turn.opposite),
      needsEngine: threatsOf.isNotEmpty,
      isInFront: isInFront,
      isChess960: game.start.position.castlesAsInChess960,
      l10n: AppLocalizations.of(context),
    )),
  );
  return planned == null ? marks : marks.clearOf({...planned.squares});
}

typedef _Board = ({
  Position position,
  MarkPlace place,
  bool hasThreats,

  /// Also while there are no threats, if some can follow. It takes time to start.
  bool needsEngine,
  bool isInFront,
  bool isChess960,
  AppLocalizations l10n,
});

/// Once for each position, however often its board is built.
final _marksProvider = Provider.autoDispose.family<List<Mark>, _Board>((ref, board) {
  final kinds = ref.watch(markSettingsProvider).at(board.place);
  return marksIn(
    board.position,
    board.hasThreats ? kinds : kinds.difference(MarkKind.againstSideToMove),
  );
});

final _boardMarksProvider = Provider.autoDispose.family<BoardMarks, _Board>((ref, board) {
  final (:position, :place, :hasThreats, :needsEngine, :isInFront, :isChess960, :l10n) = board;
  final wantsThreat =
      needsEngine && ref.watch(markSettingsProvider).at(place).contains(MarkKind.bestMove);
  final search = (
    position: hasThreats ? position : null,
    isInFront: isInFront,
    isChess960: isChess960,
  );
  return boardMarksOf(
    position,
    ref.watch(_marksProvider(board)),
    l10n,
    threat: wantsThreat ? ref.watch(threatProvider(search)).move : null,
  );
});

/// Draws [marks], and the best move of the other side if that is known.
BoardMarks boardMarksOf(
  Position position,
  List<Mark> marks,
  AppLocalizations l10n, {
  MoveNode? threat,
}) {
  if (marks.isEmpty && threat == null) return BoardMarks.none;
  final signs = <Square, Map<MarkKind, BoardSign>>{};
  final words = <MarkKind, Set<String>>{};
  final mates = <MoveNode>[];
  for (final Mark(:kind, :square, :move, :line, :count) in marks) {
    if (move != null) {
      if (mates.length == _maxMates) continue;
      mates.add(Game(position.withOtherTurn!).play(move).moves.single);
    }
    // More than one line can lead through a piece, and there can be more than one mate.
    (signs[square] ??= {})[kind] = kind.sign(count: count ?? 0);
    (words[kind] ??= {}).add(switch (line) {
      _ when move != null => mates.last.inWords(l10n),
      _ when count != null => '${square.name} $count',
      (:final from, :final to) => l10n.markBetween(square.name, from.name, to.name),
      null => square.name,
    });
  }
  if (threat != null) words[MarkKind.bestMove] = {threat.inWords(l10n)};
  return BoardMarks(
    signs: {
      for (final MapEntry(:key, :value) in signs.entries) key: [...value.values],
    },
    // The same move can be both.
    moves: {
      for (final node in [...mates, ?threat])
        if (node.onBoard case NormalMove(:final from, :final to))
          (from: from, to: to, color: MarkKind.bestMove.color),
    },
    lines: {
      for (final Mark(:kind, :line) in marks)
        if (line case (:final from, :final to)) (from: from, to: to, color: kind.color),
    },
    inWords: [
      for (final MapEntry(key: kind, value: words) in words.entries)
        '${kind.title(l10n)}: ${words.join(', ')}',
    ].join('. '),
  );
}

/// More of them say nothing new.
const _maxMates = 3;
