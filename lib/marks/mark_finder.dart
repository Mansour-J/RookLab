import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/insights/exchange.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/marks/mark.dart';

/// What to point out in [position], the most important first.
///
/// Every mark is about the piece that it stands on, and there are marks for both sides. Only the mate threat
/// is about one side: it is what the other one would do if it were its turn.
List<Mark> marksIn(Position position, Set<MarkKind> kinds) {
  if (position.isGameOver) return const [];
  final finder = MarkFinder(position);
  final found = [
    for (final kind in _byImportance)
      if (kinds.contains(kind)) ...finder.find(kind),
  ];
  return [
    for (final mark in found)
      if (!found.any((it) => it.square == mark.square && _saysMore[it.kind] == mark.kind)) mark,
  ];
}

const _byImportance = [
  MarkKind.mateThreat,
  MarkKind.undefended,
  MarkKind.trapped,
  MarkKind.pin,
  MarkKind.discoveredAttack,
  MarkKind.kingInReach,
  MarkKind.passedPawn,
  MarkKind.backwardPawn,
  MarkKind.isolatedPawn,
  MarkKind.unsupported,
  MarkKind.mobility,
];

/// Kinds that say what another one says, and more. The other one is left out then.
const _saysMore = {
  MarkKind.mateThreat: MarkKind.kingInReach,
  MarkKind.undefended: MarkKind.unsupported,
  MarkKind.trapped: MarkKind.mobility,
};

/// Finds one kind of mark at a time.
class MarkFinder {
  MarkFinder(this._position);

  final Position _position;

  Board get _board => _position.board;

  Iterable<Mark> find(MarkKind kind) => switch (kind) {
    MarkKind.undefended => _undefended(),
    MarkKind.mateThreat => _mateThreats(),
    MarkKind.discoveredAttack => _discoveredAttacks(),
    MarkKind.bestMove => const [],
    MarkKind.pin => _pins(),
    MarkKind.kingInReach => _kingsInReach(),
    MarkKind.unsupported => _unsupported(),
    MarkKind.backwardPawn => _pawns(kind, _isBackward),
    MarkKind.isolatedPawn => _pawns(kind, (pawn, side) => (_own(side) & _beside(pawn)).isEmpty),
    MarkKind.passedPawn => _pawns(kind, _isPassed),
    MarkKind.mobility => _mobility(),
    MarkKind.trapped => _trapped(),
  };

  // What can be taken

  Iterable<Mark> _undefended() sync* {
    for (final square in _board.occupied.diff(_board.kings).squares) {
      if (_canBeWon(square)) yield Mark(MarkKind.undefended, square);
    }
  }

  bool _canBeWon(Square square) {
    // Whoever is in check has to do something about it first. By the time the other side takes something, the
    // check is over.
    final isTheirTurn = _board.sideAt(square) != _position.turn;
    final checkers = isTheirTurn ? SquareSet.empty : _position.checkers;
    if (gainOn(_board, square, checkers: checkers) > 0) return true;
    final passed = _position.epSquare;
    return passed != null && passedBy(passed) == square && gainInPassing(_position) > 0;
  }

  Iterable<Mark> _unsupported() sync* {
    // Rooks that can still castle are at home. Otherwise there would be four marks from the first move on.
    for (final square in _pieces.diff(_position.castles.castlingRights).squares) {
      if (!isProtected(_board, square, checkers: _position.checkers)) {
        yield Mark(MarkKind.unsupported, square);
      }
    }
  }

  // The kings

  Iterable<Mark> _mateThreats() sync* {
    final king = _board.kingOf(_position.turn);
    final threat = _position.withOtherTurn;
    if (king == null || threat == null) return;
    for (final (:move, :after) in _checksIn(threat)) {
      if (after.isCheckmate) {
        yield Mark(MarkKind.mateThreat, king, move: move);
      }
    }
  }

  Iterable<Mark> _kingsInReach() sync* {
    for (final position in [_position, ?_position.withOtherTurn]) {
      final king = _board.kingOf(position.turn.opposite);
      if (king != null && _checksIn(position).isNotEmpty) yield Mark(MarkKind.kingInReach, king);
    }
  }

  /// The moves in [position] that give check.
  static Iterable<({NormalMove move, Position after})> _checksIn(Position position) sync* {
    for (final MapEntry(key: from, value: targets) in position.legalMoves.entries) {
      final isPawn = position.board.pawns.has(from);
      for (final to in targets.squares) {
        // Whatever a rook or a bishop could do, a queen can do too.
        final roles = isPawn && SquareSet.backranks.has(to)
            ? const [Role.queen, Role.knight]
            : const [null];
        for (final role in roles) {
          final move = NormalMove(from: from, to: to, promotion: role);
          final after = position.playUnchecked(move);
          if (after.isCheck) yield (move: move, after: after);
        }
      }
    }
  }

  // Lines

  /// The first two pieces on each line of each queen, rook and bishop.
  late final List<({Square slider, Square front, Square back})> _lines = [
    for (final slider in slidersOf(_board).squares)
      for (final front in (_seenFrom(slider) & _board.occupied).squares)
        if ((_seenFrom(slider, through: front).diff(_seenFrom(slider)) & _board.occupied).first
            case final back?)
          (slider: slider, front: front, back: back),
  ];

  SquareSet _seenFrom(Square square, {Square? through}) => attacks(
    _board.pieceAt(square)!,
    square,
    through == null ? _board.occupied : _board.occupied.withoutSquare(through),
  );

  Iterable<Mark> _pins() sync* {
    for (final (:slider, :front, :back) in _lines) {
      final side = _board.sideAt(front)!;
      if (_board.sideAt(slider) == side || _board.sideAt(back) != side) continue;
      if (!_couldLeave(front, slider)) continue;
      final isPinned =
          _board.kings.has(back) ||
          _valueOf(back) > _valueOf(front) &&
              !_seenFrom(front).has(slider) &&
              _isGivenUp(back, front);
      if (isPinned) yield Mark(MarkKind.pin, front, line: (from: slider, to: back));
    }
  }

  /// Whether the piece on [front] could leave its line to [slider] if nothing stood behind it. A pawn that can
  /// only go on along its file is not held back by anything.
  bool _couldLeave(Square front, Square slider) {
    final piece = _board.pieceAt(front)!;
    final line = ray(slider, front);
    if (piece.role != Role.pawn) {
      return _seenFrom(front).diff(line).diff(_board.bySide(piece.color)).isNotEmpty;
    }
    final next = _next(front, piece.color);
    final passed = piece.color == _position.turn ? _position.epSquare : null;
    var targets = _seenFrom(front) & _board.bySide(piece.color.opposite);
    if (!_board.occupied.has(next)) targets = targets.withSquare(next);
    if (passed != null && _seenFrom(front).has(passed)) targets = targets.withSquare(passed);
    return targets.diff(line).isNotEmpty;
  }

  /// Whether the other side wins more on [square] once the piece on [front] has gone.
  bool _isGivenUp(Square square, Square front) {
    int gain(Board board) => gainOn(board, square, checkers: _position.checkers);
    return gain(_board.removePieceAt(front)) > gain(_board);
  }

  Iterable<Mark> _discoveredAttacks() sync* {
    for (final (:slider, :front, :back) in _lines) {
      final side = _board.sideAt(slider)!;
      if (_board.sideAt(front) != side || _board.sideAt(back) == side) continue;
      if (_board.pawns.has(back) || !_isWorthAttacking(back, slider, front)) continue;
      final line = between(slider, back).withSquare(back);
      if (_asIfToMove(side).legalMovesOf(front).diff(line).isEmpty) continue;
      yield Mark(MarkKind.discoveredAttack, front, line: (from: slider, to: back));
    }
  }

  bool _isWorthAttacking(Square target, Square slider, Square front) {
    if (_board.kings.has(target)) return true;
    if (!_isGivenUp(target, front)) return false;
    // What can take the attacker is not in danger.
    final without = _board.removePieceAt(front);
    return !_seenFrom(target, through: front).has(slider) ||
        _valueOf(target) > _valueOf(slider) &&
            gainOn(without, slider, checkers: _position.checkers) == 0;
  }

  // Where pieces can go

  /// Everything but pawns and kings.
  SquareSet get _pieces => _board.occupied.diff(_board.pawns | _board.kings);

  /// Where the piece on [square] can go, and which of that is safe. As if it were its turn.
  ({SquareSet all, List<Square> safe}) _movesOf(Square square) {
    final all = _asIfToMove(_board.sideAt(square)!).legalMovesOf(square);
    return (all: all, safe: [...all.squares.where((to) => isSafe(_board, square, to))]);
  }

  Position _asIfToMove(Side side) =>
      side == _position.turn ? _position : _position.copyWith(turn: side, epSquare: null);

  Iterable<Mark> _mobility() sync* {
    if (_position.isCheck) return;
    for (final square in _pieces.squares) {
      yield Mark(MarkKind.mobility, square, count: _movesOf(square).safe.length);
    }
  }

  Iterable<Mark> _trapped() sync* {
    if (_position.isCheck) return;
    for (final square in _pieces.squares) {
      final (:all, :safe) = _movesOf(square);
      // At the start most pieces cannot move at all, and nobody would call them trapped.
      if (safe.isEmpty && (all.isNotEmpty || _canBeWon(square))) {
        yield Mark(MarkKind.trapped, square);
      }
    }
  }

  // Pawns

  Iterable<Mark> _pawns(MarkKind kind, bool Function(Square pawn, Side side) isOne) sync* {
    for (final side in Side.values) {
      for (final pawn in _own(side).squares) {
        if (isOne(pawn, side)) yield Mark(kind, pawn);
      }
    }
  }

  SquareSet _own(Side side) => _board.piecesOf(side, Role.pawn);

  static Square _next(Square pawn, Side side) => Square(pawn + (side == Side.white ? 8 : -8));

  /// The files next to that of [pawn].
  static SquareSet _beside(Square pawn) => [
    for (final step in const [-1, 1])
      if (pawn.file.offset(step) case final file?) SquareSet.fromFile(file),
  ].fold(SquareSet.empty, (all, file) => all | file);

  /// All ranks that are still in front of [pawn].
  static SquareSet _ahead(Square pawn, Side side) => side == Side.white
      ? SquareSet.full.shl(8 * (pawn.rank + 1))
      : SquareSet.full.shr(8 * (8 - pawn.rank));

  bool _isBackward(Square pawn, Side side) {
    final others = _own(side) & _beside(pawn);
    return others.isNotEmpty &&
        others.diff(_ahead(pawn, side)).isEmpty &&
        pawnAttacks(side, _next(pawn, side)).isIntersected(_own(side.opposite));
  }

  bool _isPassed(Square pawn, Side side) {
    // It is not past a pawn that can still take it in passing.
    final passed = _position.epSquareOf(EnPassantMode.legal);
    if (passed != null && passedBy(passed) == pawn) return false;
    final way = (SquareSet.fromFile(pawn.file) | _beside(pawn)) & _ahead(pawn, side);
    return way.isDisjoint(_own(side.opposite));
  }

  int _valueOf(Square square) => valueOf(_board.roleAt(square)!);
}
