// Many of these positions are from the tests of BlunderFind, on which the rules are based.
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/danger.dart';
import 'package:rooklab/insights/explanation.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';

import '../support/chess.dart';

/// The report on [played], to which [answer] is the best answer.
ReviewedMove _reviewed(String fen, String played, String? answer, {Score? after}) {
  final game = gameFrom(fen, [played]);
  return ReviewedMove(
    game.moves.single,
    positionBefore: game.start.position,
    before: const AnalysedPosition(PawnScore(0)),
    after: AnalysedPosition(after ?? const PawnScore(0), [if (answer != null) move(answer)]),
  );
}

Punishment _punishment(String fen, String played, String? answer, {Score? after}) =>
    Punishment.of(_reviewed(fen, played, answer, after: after));

/// What the last of these [moves] threatens, if the engine then sees [pawns] more for the side that made it.
Danger? _dangerAfter(String moves, {String? fen, required double pawns}) {
  var position = fen == null ? Chess.initial : positionFrom(fen);
  final [...before, last] = moves.split(' ');
  for (final san in before) {
    position = position.play(position.parseSan(san)!);
  }
  final centipawns = (100 * pawns).round();
  return Danger.of(
    position,
    position.parseSan(last),
    PawnScore(position.turn == Side.white ? centipawns : -centipawns),
  );
}

void main() {
  group('tactics', () {
    ({Tactic tactic, List<Square> targets})? find(String fen, String uci) =>
        tacticOf(positionFrom(fen), move(uci));

    for (final (name, fen, uci, tactic, targets) in [
      ('a knight forks', '2r3k1/8/8/3N4/8/8/8/6K1 w - - 0 1', 'd5e7', Tactic.fork, ['c8', 'g8']),
      ('a bishop pins', '4k3/8/2n5/8/8/8/8/4KB2 w - - 0 1', 'f1b5', Tactic.pin, ['c6', 'e8']),
      ('a rook skewers', '3q4/8/8/8/3k4/8/8/R5K1 w - - 0 1', 'a1d1', Tactic.skewer, ['d4', 'd8']),
      (
        'a knight discovers an attack and makes a threat',
        '3qk3/6r1/8/8/3N4/8/8/3RK3 w - - 0 1',
        'd4f5',
        Tactic.discoveredAttack,
        ['d8'],
      ),
      // The other way along the board.
      ('Black forks', '6k1/8/8/8/3n4/8/8/2R3K1 b - - 0 1', 'd4e2', Tactic.fork, ['c1', 'g1']),
    ]) {
      test(name, () {
        final found = find(fen, uci);
        expect(found?.tactic, tactic);
        expect(found?.targets.map((square) => square.name), unorderedEquals(targets));
      });
    }

    for (final (name, fen, uci) in [
      ('a discovered attack without a second threat', '3qk3/8/8/8/3N4/8/8/3RK3 w - - 0 1', 'd4b3'),
      ('a fork by a piece that can be taken', '2r2bk1/8/8/3N4/8/8/8/6K1 w - - 0 1', 'd5e7'),
      ('a rook that goes back along its file', '4q2k/8/8/4R3/8/8/8/6K1 w - - 0 1', 'e5e2'),
      ('a queen that looks at a rook behind a knight', 'r6k/8/n7/8/8/8/8/1Q4K1 w - - 0 1', 'b1a1'),
      ('an ordinary move', '4k3/7p/8/8/8/8/8/R3K3 w - - 0 1', 'a1a2'),
      ('castling', 'r3k3/8/8/8/8/8/8/4K2R w K - 0 1', 'e1h1'),
    ]) {
      test('$name has no name', () => expect(find(fen, uci), isNull));
    }
  });

  group('what comes a move later', () {
    const opera = 'e4 e5 Nf3 d6 d4 Bg4 dxe5 Bxf3 Qxf3 dxe5 Bc4 Nf6 Qb3';
    const pinned = '4k3/pp4pp/3p4/4n3/8/8/PP1P2PP/4R1K1 w - - 0 1';

    for (final (name, moves, fen, targets) in [
      ('two pawns, of which one falls', opera, null, ['b7', 'f7']),
      ('two pawns, for Black', 'e4 e5 Nf3 Qf6 Bc4 Qg6', null, ['e4', 'g2']),
      ('a knight that cannot leave', 'd4', pinned, ['e5']),
      ('a pawn that nothing can help', 'Kb6', '7k/8/p7/P1K5/7p/8/8/8 w - - 0 1', ['a6']),
      // After 5… b5 White takes that pawn.
      (
        'a pawn that can only be saved for another',
        'd4 Nf6 c4 e6 Nf3 d5 Nc3 dxc4 e3',
        null,
        ['c4'],
      ),
    ]) {
      test('is $name', () {
        final danger = _dangerAfter(moves, fen: fen, pawns: 20)!;
        expect(danger.isMate, isFalse);
        expect(danger.targets.map((square) => square.name), unorderedEquals(targets));
      });
    }

    test('is a mate', () {
      for (final moves in ['e4 e5 Bc4 Nc6 Qh5', 'e4 e5 a3 Bc5 a4 Qf6']) {
        expect(_dangerAfter(moves, pawns: 0)?.isMate, isTrue, reason: moves);
      }
    });

    for (final (name, moves, fen) in [
      ('one move protects both', 'Qb3', '4k3/pp3p1p/8/3q4/8/8/PP4PP/3Q2K1 w - - 0 1'),
      ('the pawn can go on', 'Qb3', 'q3k3/1p6/8/8/8/8/6PP/3Q2K1 w - - 0 1'),
      ('the knight can leave for a pawn', 'e4 e5 Nf3 Nc6 c3 Nf6 d4 Nxe4 d5', null),
      ('the other side attacks something too', 'e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4 exd4 e5', null),
      ('the queens are exchanged', 'Rd8', 'r5k1/pp3pp1/1q5p/8/3Q4/1P6/P4PPK/3R4 b - - 0 1'),
      ('it takes something', 'e4 d5 exd5', null),
      ('it is a check', 'e4 f6 Qh5+', null),
      ('it attacks nothing', 'e4 e5 Nc3', null),
      ('it is stalemate', 'Kb6', 'k7/p7/P1K5/8/8/8/8/8 w - - 0 1'),
    ]) {
      test('is not said if $name', () {
        expect(_dangerAfter(moves, fen: fen, pawns: 20), isNull);
      });
    }

    test('is not said if the engine does not agree', () {
      expect(_dangerAfter(opera, pawns: 0.4), isNull);
      expect(_dangerAfter(opera, pawns: 1.5), isNotNull);
      // White has a rook more already.
      const ahead = '4k3/pp4pp/3p4/4n3/8/8/PP1P2PP/R3R1K1 w - - 0 1';
      expect(_dangerAfter('d4', fen: ahead, pawns: 7), isNull);
      expect(_dangerAfter('d4', fen: ahead, pawns: 9), isNotNull);
    });

    test('is nothing without an answer, or if the engine sees a mate', () {
      final position = positionFrom(pinned);
      expect(Danger.of(position, null, const PawnScore(500)), isNull);
      expect(Danger.of(position, move('d2d4'), const MateScore(Side.white, 9)), isNull);
    });

    test('is only what the engine goes on to take, wherever it is by then', () {
      final danger = _dangerAfter('Kb6', fen: 'k7/8/p7/P1K5/7p/8/8/8 w - - 0 1', pawns: 20)!;
      bool isTaken(String line) => danger.isTakenIn([for (final uci in line.split(' ')) move(uci)]);
      expect(isTaken('c5b6 h4h3 b6a6'), isTrue);
      expect(isTaken('c5b6 a6a5 b6a5'), isTrue);
      expect(isTaken('c5b6 h4h3 b6c7'), isFalse);
      expect(isTaken('c5b6 h4h3'), isFalse);
      expect(isTaken('c5b6'), isFalse);
    });
  });

  group('the cause of a mistake', () {
    const afterNf3 = 'rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2';
    const afterE4 = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1';

    for (final (name, fen, played, answer, cause) in [
      ('a queen for nothing', afterNf3, 'd8h4', 'f3h4', MistakeCause.freePiece),
      (
        'a bad exchange',
        'r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3',
        'c6d4',
        'f3d4',
        MistakeCause.tactic,
      ),
      (
        'an even exchange',
        'rn1qkbnr/ppp2ppp/3p4/4P3/4P1b1/5N2/PPP2PPP/RNBQKB1R b KQkq - 0 4',
        'g4f3',
        'd1f3',
        MistakeCause.position,
      ),
      // It takes a pawn for a queen.
      (
        'an uneven exchange',
        '3rk3/3p4/8/8/8/8/8/3Q2K1 w - - 0 1',
        'd1d7',
        'd8d7',
        MistakeCause.freePiece,
      ),
      ('a check', afterE4, 'f7f6', 'd1h5', MistakeCause.tactic),
      ('nothing at once', afterNf3, 'a7a6', 'b1c3', MistakeCause.position),
      // Neither a check nor a capture, but two rooks at once.
      ('a quiet fork', 'r3r1k1/7p/8/1N6/8/8/8/6K1 b - - 0 1', 'h7h6', 'b5c7', MistakeCause.tactic),
    ]) {
      test(name, () => expect(_punishment(fen, played, answer).cause, cause));
    }

    test('a mate comes before everything else', () {
      final result = _punishment(afterNf3, 'g8f6', 'f3e5', after: const MateScore(Side.white, 2));
      expect(result.cause, MistakeCause.mate);
      expect(result.blow, isNull);
    });

    test('without an answer, it is the position', () {
      expect(_punishment(afterNf3, 'a7a6', null).cause, MistakeCause.position);
    });

    for (final (fen, played, answer, blow) in [
      ('3rk3/8/8/8/8/8/8/Q5K1 w - - 0 1', 'a1d4', 'd8d4', Blow.movedFree),
      ('3rk3/8/8/8/8/4P3/8/Q5K1 w - - 0 1', 'a1d4', 'd8d4', Blow.movedTraded),
      ('r6k/8/8/8/N7/8/8/6K1 w - - 0 1', 'g1h2', 'a8a4', Blow.otherLoose),
      ('3r2k1/8/8/8/3N4/8/1B6/6K1 w - - 0 1', 'b2a3', 'd8d4', Blow.otherUnguarded),
      ('3r2k1/8/8/8/3N4/4P3/8/6K1 w - - 0 1', 'g1h2', 'd8d4', Blow.otherTraded),
      ('3r2k1/8/8/8/3N4/8/8/3Q2K1 w - - 0 1', 'd4f5', 'd8d1', Blow.openedLine),
      ('3r2k1/8/8/8/8/8/P7/6K1 w - - 0 1', 'a2a3', 'd8d1', Blow.check),
      ('3r2k1/8/8/8/8/8/P7/6K1 w - - 0 1', 'a2a3', 'd8d7', null),
    ]) {
      test('$played $answer hits ${blow?.name ?? 'nothing'}', () {
        expect(_punishment(fen, played, answer).blow, blow);
      });
    }

    test('a piece can be trapped, by the mistake itself', () {
      const fen = 'r4b1r/pp1k1pp1/3p3p/3P1b2/3p4/1P1P3P/P1PB2P1/4RRK1 b - - 2 17';
      final result = _punishment(fen, 'g7g6', 'g2g4');
      expect(result.cause, MistakeCause.tactic);
      expect(result.threat, (
        square: Square.f5,
        role: Role.bishop,
        isTrapped: true,
        isBlockedByMistake: true,
      ));
      expect(_punishment(fen, 'g7g6', 'a2a3').threat, isNull);
    });
  });

  group('a chance', () {
    ChanceKind find(
      String fen,
      String mistake,
      String best, {
      bool isMate = false,
      String? played,
    }) {
      final before = positionFrom(fen);
      return chanceKindOf(
        before: before,
        mistake: move(mistake),
        position: before.play(move(mistake)),
        best: move(best),
        isMate: isMate,
        played: played == null ? null : move(played),
      );
    }

    for (final (fen, mistake, best, kind) in [
      ('3qk3/8/8/8/8/8/8/3RK3 b - - 0 1', 'd8d5', 'd1d5', ChanceKind.movedFree),
      ('3qk3/8/4p3/8/8/8/8/3RK3 b - - 0 1', 'd8d5', 'd1d5', ChanceKind.movedTraded),
      ('4k3/8/8/n7/8/8/8/R3K3 b - - 0 1', 'e8e7', 'a1a5', ChanceKind.otherLoose),
      ('3bk3/8/8/n7/8/8/8/R3K3 b - - 0 1', 'd8e7', 'a1a5', ChanceKind.otherUnguarded),
      ('4k3/8/1p6/n7/8/8/8/R3K3 b - - 0 1', 'e8e7', 'a1a5', ChanceKind.otherTraded),
      ('3qk3/8/8/3n4/8/8/8/3RK3 b - - 0 1', 'd5f4', 'd1d8', ChanceKind.openedLine),
      ('4k3/7p/8/8/8/8/8/R3K3 b - - 0 1', 'h7h6', 'a1a8', ChanceKind.check),
      ('4k3/7p/8/8/8/8/8/R3K3 b - - 0 1', 'h7h6', 'a1a2', ChanceKind.quiet),
      ('4k3/7p/8/n7/8/8/8/1R2K3 b - - 0 1', 'h7h6', 'b1a1', ChanceKind.attack),
      ('4k3/7p/8/8/8/8/8/4K2R b K - 0 1', 'h7h6', 'e1h1', ChanceKind.quiet),
    ]) {
      test('$mistake $best is ${kind.name}', () => expect(find(fen, mistake, best), kind));
    }

    test('can be a mate, or for another piece', () {
      const rook = '4k3/7p/8/8/8/8/8/R3K3 b - - 0 1';
      expect(find(rook, 'h7h6', 'a1a8', isMate: true), ChanceKind.mate);
      const two = '3qk3/8/8/8/8/8/8/1B1RK3 b - - 0 1';
      expect(find(two, 'd8d3', 'b1d3', played: 'd1d3'), ChanceKind.wrongPiece);
      expect(find(two, 'd8d3', 'b1d3', played: 'e1f2'), ChanceKind.movedFree);
    });
  });

  group('what a move does', () {
    MoveIdeas ideas(String fen, String uci) => MoveIdeas.of(positionFrom(fen), move(uci));
    List<String> names(List<PieceOnSquare> pieces) => [
      for (final (:role, :square) in pieces) '${role.name} ${square.name}',
    ];

    test('names a tactic, and does not call its pieces threatened as well', () {
      final result = ideas('r3k3/8/8/3N4/8/8/8/4K3 w - - 0 1', 'd5c7');
      expect(result.tactic, Tactic.fork);
      expect(names(result.tacticPieces), contains('rook a8'));
      expect(result.threatens, isEmpty);
      expect(result.isCheck, isTrue);
    });

    test('takes pieces out of danger', () {
      expect(ideas('4k3/8/8/4p3/3Q4/8/8/4K3 w - - 0 1', 'd4d1').rescues, (
        role: Role.queen,
        square: Square.d4,
      ));
      expect(names(ideas('4k3/8/8/8/8/r4N2/8/4K2R w - - 0 1', 'h1h3').saves), ['knight f3']);
      final protects = ideas('4k3/8/8/8/8/R7/3Q4/6K1 w - - 0 1', 'd2b2');
      expect(names(protects.protects), ['rook a3']);
      // Every other move protects a piece that has not moved yet.
      expect(ideas('4k3/8/8/8/8/8/3Q4/R5K1 w - - 0 1', 'd2b2').protects, isEmpty);
      expect(protects.saves, isEmpty);
    });

    test('threatens, unless the piece is given away', () {
      expect(names(ideas('4k3/5pp1/8/7Q/8/8/8/4K3 b - - 0 1', 'g7g6').threatens), ['queen h5']);
      expect(ideas('4k3/8/2p5/8/5q2/8/2N5/4K3 w - - 0 1', 'c2d4').threatens, isEmpty);
    });

    test('has nothing to say about a quiet move or castling', () {
      for (final (fen, uci) in [
        ('4k3/8/8/8/8/8/4P3/4K3 w - - 0 1', 'e2e3'),
        ('4k3/8/8/8/8/8/8/4K2R w K - 0 1', 'e1h1'),
      ]) {
        final result = ideas(fen, uci);
        expect(result.tactic, isNull);
        expect(result.captured, isNull);
        expect(result.rescues, isNull);
        expect([...result.threatens, ...result.saves, ...result.protects], isEmpty);
      }
    });

    test('takes a pawn en passant', () {
      final result = ideas('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1', 'e5d6');
      expect(result.captured, (role: Role.pawn, square: Square.d6));
    });
  });

  test('says how a side stands', () {
    expect(Standing.of(const PawnScore(300), Side.white), Standing.winning);
    expect(Standing.of(const PawnScore(300), Side.black), Standing.losing);
    expect(Standing.of(const PawnScore(299), Side.white), Standing.better);
    expect(Standing.of(const PawnScore(-100), Side.white), Standing.worse);
    expect(Standing.of(const PawnScore(50), Side.black), Standing.slightlyWorse);
    expect(Standing.of(const PawnScore(0), Side.black), Standing.equal);
    expect(Standing.of(const MateScore(Side.black, 3), Side.black), Standing.winning);
  });

  test('explains a mistake', () {
    final explanation = Explanation(
      ReviewedMove(
        gameFrom('4k3/8/8/8/8/8/6q1/R3K3 b - - 0 1', ['g2a2']).moves.single,
        positionBefore: positionFrom('4k3/8/8/8/8/8/6q1/R3K3 b - - 0 1'),
        before: AnalysedPosition(const MateScore(Side.black, 4), [move('g2e4')]),
        after: AnalysedPosition(const PawnScore(400), [move('a1a2')]),
      ),
    );
    expect(explanation.missedMate, 4);
    expect(explanation.mateAgainst, isNull);
    expect(explanation.best?.san, 'Qe4+');
    expect(explanation.answer?.san, 'Rxa2');
    expect((explanation.before, explanation.after), (Standing.winning, Standing.losing));
    expect(explanation.punishment.blow, Blow.movedFree);
    expect(explanation.answerIdeas?.captured?.role, Role.queen);
    expect(explanation.bestIdeas?.isCheck, isTrue);
  });
}
