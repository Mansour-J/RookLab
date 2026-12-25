import 'package:dartchess/dartchess.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// What is on the board, for people who listen to it.
extension PositionWords on Board {
  /// Such as "White: king g1, rooks a1 f1, pawns a2 b2. Black: king e8, pawn h7".
  String inWords(AppLocalizations l10n) => [
    l10n.whitePieces(_piecesOf(Side.white, l10n)),
    l10n.blackPieces(_piecesOf(Side.black, l10n)),
  ].join('. ');

  String _piecesOf(Side side, AppLocalizations l10n) => [
    for (final (role, nameOf) in [
      (Role.king, l10n.kings),
      (Role.queen, l10n.queens),
      (Role.rook, l10n.rooks),
      (Role.bishop, l10n.bishops),
      (Role.knight, l10n.knights),
      (Role.pawn, l10n.pawns),
    ])
      if (piecesOf(side, role).squares.map((square) => square.name).toList()..sort()
          case final squares when squares.isNotEmpty)
        '${nameOf(squares.length)} ${squares.join(' ')}',
  ].join(', ');
}
