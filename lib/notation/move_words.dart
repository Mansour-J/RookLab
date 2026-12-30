import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart' show Color, ColorScheme;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The judgements on a move, or on the position after it, that have a sign most players know.
///
/// PGN has numbers for many more. Those are kept when a game is copied, but not shown.
enum _Judgement {
  goodMove(1, '!'),
  mistake(2, '?'),
  brilliantMove(3, '!!'),
  blunder(4, '??'),
  interestingMove(5, '!?'),
  dubiousMove(6, '?!'),
  equal(10, ' ='),
  unclear(13, ' ∞'),
  whiteSlightlyBetter(14, ' +/='),
  blackSlightlyBetter(15, ' =/+'),
  whiteBetter(16, ' +/−'),
  blackBetter(17, ' −/+'),
  whiteWinning(18, ' +−'),
  blackWinning(19, ' −+'),
  novelty(146, ' N');

  const _Judgement(this.glyph, this.sign);

  /// The number in PGN.
  final int glyph;

  final String sign;

  String inWords(AppLocalizations l10n) => switch (this) {
    goodMove => l10n.goodMove,
    mistake => l10n.mistake,
    brilliantMove => l10n.brilliantMove,
    blunder => l10n.blunder,
    interestingMove => l10n.interestingMove,
    dubiousMove => l10n.dubiousMove,
    equal => l10n.equalPosition,
    unclear => l10n.unclearPosition,
    whiteSlightlyBetter => l10n.whiteSlightlyBetter,
    blackSlightlyBetter => l10n.blackSlightlyBetter,
    whiteBetter => l10n.whiteBetter,
    blackBetter => l10n.blackBetter,
    whiteWinning => l10n.whiteWinning,
    blackWinning => l10n.blackWinning,
    novelty => l10n.novelty,
  };
}

/// The judgements on a move that people can choose, by their number in PGN: from `!!` to `??`.
final moveGlyphs = {
  for (final judgement in const [
    _Judgement.brilliantMove,
    _Judgement.goodMove,
    _Judgement.interestingMove,
    _Judgement.dubiousMove,
    _Judgement.mistake,
    _Judgement.blunder,
  ])
    judgement.glyph: judgement.sign,
};

String glyphName(int glyph, AppLocalizations l10n) =>
    _Judgement.values.firstWhere((judgement) => judgement.glyph == glyph).inWords(l10n);

/// Moves as a player would say them, for screen readers, which make little of `Nxe5+!?`.
extension MoveWords on MoveNode {
  /// Such as "knight takes e5, check".
  String inWords(AppLocalizations l10n) {
    final words = _withoutCheck(l10n);
    return switch (san[san.length - 1]) {
      '+' => l10n.spokenCheck(words),
      '#' => l10n.spokenCheckmate(words),
      _ => words,
    };
  }

  /// With its number and with what is thought of it: "12. knight takes e5, check, interesting move".
  String inFullWords(AppLocalizations l10n) => [
    '$number${side == Side.white ? '.' : '…'} ${inWords(l10n)}',
    for (final judgement in _judgements) judgement.inWords(l10n),
  ].join(', ');

  /// What to print after the move to show what is thought of it: `!?`, or `! +/=`.
  String get signs => _judgements.map((judgement) => judgement.sign).join();

  /// The colour for the [signs], if they say that the move is particularly good or bad.
  Color? signColor(ColorScheme colors) => switch (_judgements.firstOrNull) {
    _Judgement.blunder => colors.blunder,
    _Judgement.mistake => colors.mistake,
    _Judgement.dubiousMove => colors.inaccuracy,
    _Judgement.goodMove || _Judgement.brilliantMove => colors.goodMove,
    _ => null,
  };

  Iterable<_Judgement> get _judgements =>
      _Judgement.values.where((judgement) => glyphs.contains(judgement.glyph));

  String _withoutCheck(AppLocalizations l10n) {
    if (isNullMove) return l10n.spokenNullMove;
    if (san.startsWith('O-O-O')) return l10n.spokenCastlingQueenside;
    if (san.startsWith('O-O')) return l10n.spokenCastlingKingside;

    final match = _san.firstMatch(san)!;
    final [role, origin, capture, square, promotion] = match.groups(const [1, 2, 3, 4, 5]);
    final mover = [
      if (role != null) Role.fromChar(role)!.name(l10n),
      if (origin!.isNotEmpty) origin,
    ].join(' ');
    final words = capture != null
        ? l10n.spokenCapture(mover, square!)
        : [if (mover.isNotEmpty) mover, square!].join(' ');
    return promotion == null
        ? words
        : l10n.spokenPromotion(words, Role.fromChar(promotion)!.name(l10n));
  }

  static final _san = RegExp(r'^([KQRBN])?([a-h]?[1-8]?)(x)?([a-h][1-8])(?:=([QRBN]))?[+#]?$');
}

/// Names the piece that makes [move], which is less than the move: "Look at your knight on f3".
String pieceHint(AppLocalizations l10n, Position position, Move move) {
  final from = (move as NormalMove).from;
  return l10n.hintPiece(position.board.roleAt(from)!.name(l10n), from.name);
}

extension RoleName on Role {
  String name(AppLocalizations l10n) => switch (this) {
    Role.pawn => l10n.pawn,
    Role.knight => l10n.knight,
    Role.bishop => l10n.bishop,
    Role.rook => l10n.rook,
    Role.queen => l10n.queen,
    Role.king => l10n.king,
  };
}
