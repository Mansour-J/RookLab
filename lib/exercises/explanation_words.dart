import 'package:dartchess/dartchess.dart' show Side, Square;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/insights/explanation.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A question that a player asks about a move, and the answer.
typedef MoveQuestion = ({String question, String answer});

/// Says in words what an [Explanation] knows.
class ExplanationWords {
  ExplanationWords(this._l10n, this._explanation, {required Side? user, required this._nameOf})
    : _who = _whoIs(_explanation.move.node.side, user);

  final AppLocalizations _l10n;
  final Explanation _explanation;

  /// How a move is written: with figurines to look at it, or in words to listen to it.
  final String Function(MoveNode move) _nameOf;

  /// Who made the move, as the texts have it.
  final String _who;

  static String _whoIs(Side side, Side? user) => side == user ? 'you' : side.name;

  List<MoveQuestion> get questions => [
    (question: _l10n.whatDidItCost, answer: _cost),
    if (better case final answer?) (question: _l10n.whatWasBetter, answer: answer),
    (question: _l10n.whyWasItWrong, answer: _reason),
    if (_answer case final answer?) (question: _l10n.whatComesNow, answer: answer),
  ];

  /// Whether the last position of a game was worth playing on, for the side that gave up.
  static MoveQuestion resigned(
    AppLocalizations l10n, {
    required Side side,
    required Side? user,
    required Standing standing,
    required MoveNode? best,
    required String Function(MoveNode move) nameOf,
  }) {
    final who = _whoIs(side, user);
    final after = l10n.standing(standing.name);
    return (
      question: l10n.wasItTimeToResign,
      answer: standing == Standing.losing
          ? l10n.resignInTime
          : best == null
          ? l10n.resignTooEarly(who, after)
          : l10n.resignTooEarlyMove(who, after, nameOf(best)),
    );
  }

  /// Why the move was wrong, for somebody who is in the middle of a game and does not want to read much.
  String get inShort {
    final Explanation(:move, :missedMate, :mateAgainst, :punishment, :danger) = _explanation;
    if (missedMate != null && mateAgainst == null) return _cost;
    final hasReason =
        mateAgainst != null ||
        !punishment.isExchange &&
            (punishment.cause != MistakeCause.position ||
                punishment.threat != null ||
                danger != null);
    return [
      ?move.explanation(_l10n),
      // Where the rules cannot tell why, it says more what the move has changed.
      if (hasReason) _reason else ...[_cost, ?_answer],
    ].join(' ');
  }

  String get _before => _l10n.standing(_explanation.before.name);
  String get _after => _l10n.standing(_explanation.after.name);

  String get _cost {
    final Explanation(:before, :after, :missedMate, :mateAgainst) = _explanation;
    if (missedMate != null) return _l10n.costMissedMate(missedMate, _who, _after);
    if (mateAgainst != null) return _l10n.costMateAgainst(_who, _before, mateAgainst);
    if (before != after) return _l10n.costOfMove(_who, _before, _after);
    return after.index > Standing.equal.index
        ? _l10n.costOfMoveSame(_who, _after)
        : _l10n.costOfMoveSameBad(_who, _after);
  }

  /// What the engine would have played, and what is good about that.
  String? get better {
    final Explanation(:best, :bestIdeas, :missedMate) = _explanation;
    if (best == null) return null;
    final name = _nameOf(best);
    return [
      if (missedMate != null)
        _l10n.betterMoveMate(name, missedMate)
      else
        _l10n.betterMove(name, _who, _before),
      ...bestIdeas!.inWords(_l10n),
    ].join(' ');
  }

  String get _reason {
    final Explanation(:answer, :missedMate, :mateAgainst, :punishment, :danger) = _explanation;
    if (mateAgainst != null) return _l10n.whyMate(mateAgainst);
    if (missedMate != null) return _l10n.whyMissedMate;
    final Punishment(:cause, :blow, :tactic, :threat) = punishment;
    final captured = _explanation.answerIdeas?.captured;
    final hint = switch (blow) {
      Blow.otherUnguarded => _l10n.whyUnguarded,
      Blow.otherLoose => _l10n.whyLoose,
      Blow.openedLine => _l10n.whyOpenedLine,
      _ => null,
    };
    if (answer == null) return _l10n.whyPosition;
    final name = _nameOf(answer);
    final reason = switch (cause) {
      MistakeCause.freePiece => _l10n.whyFreePiece(_l10n.namesOf([captured!])),
      _ when punishment.isExchange => _l10n.whyExchange,
      _ when captured != null => _l10n.whyTraded(name, _l10n.namesOf([captured])),
      MistakeCause.tactic when _explanation.answerIdeas!.isCheck => _l10n.whyCheck(name),
      _ when threat != null && threat.isTrapped =>
        (threat.isBlockedByMistake ? _l10n.whyTrappedByMove : _l10n.whyTrapped)(
          name,
          _l10n.pieceNamed((role: threat.role, square: threat.square)),
        ),
      _ when tactic != null => _l10n.whyTactic(name),
      _ when danger != null && danger.isMate => _l10n.whyMateThreat(name),
      _ when danger != null => _l10n.whyDanger(
        name,
        _l10n.namesOf([for (final square in danger.targets) _pieceAfterMistake(square)]),
        danger.targets.length,
      ),
      _ when threat != null => _l10n.whyThreat(
        name,
        _l10n.pieceNamed((role: threat.role, square: threat.square)),
      ),
      _ => _l10n.whyPosition,
    };
    return [reason, ?hint].join(' ');
  }

  PieceOnSquare _pieceAfterMistake(Square square) =>
      (role: _explanation.move.node.position.board.roleAt(square)!, square: square);

  String? get _answer {
    final Explanation(:answer, :answerIdeas) = _explanation;
    if (answer == null) return null;
    return [_l10n.bestAnswer(_nameOf(answer)), ...answerIdeas!.inWords(_l10n)].join(' ');
  }
}

extension MoveIdeasWords on MoveIdeas {
  /// What the move does, a sentence for each thing.
  List<String> inWords(AppLocalizations l10n) => [
    if (captured case final captured?) l10n.moveTakes(l10n.namesOf([captured])),
    if (isMate)
      l10n.moveMates
    else ...[
      if (isCheck) l10n.moveChecks,
      if (tactic case final tactic?)
        switch (tactic) {
          Tactic.fork => l10n.moveForks,
          Tactic.pin => l10n.movePins,
          Tactic.skewer => l10n.moveSkewers,
          Tactic.discoveredAttack => l10n.moveDiscovers,
        }(l10n.namesOf(tacticPieces)),
      if (threatens.isNotEmpty) l10n.moveThreatens(l10n.namesOf(threatens)),
      if (rescues case final piece?) l10n.moveRescues(l10n.pieceNamed(piece)),
      if (saves.isNotEmpty) l10n.moveSaves(l10n.namesOf(saves)),
      if (protects.isNotEmpty) l10n.moveProtects(l10n.namesOf(protects)),
    ],
  ];
}

extension on AppLocalizations {
  String pieceNamed(PieceOnSquare piece) => pieceOn(piece.role.name, piece.square.name);

  String namesOf(List<PieceOnSquare> pieces) {
    final names = pieces.map(pieceNamed).toList();
    if (names.length == 1) return names.single;
    return listEnd(names.take(names.length - 1).join(', '), names.last);
  }
}
