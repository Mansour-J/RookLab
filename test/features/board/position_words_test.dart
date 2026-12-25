import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/features/board/position_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  for (final (fen, words) in [
    (
      kInitialFEN,
      'White: king e1, queen d1, rooks a1 h1, bishops c1 f1, knights b1 g1, '
          'pawns a2 b2 c2 d2 e2 f2 g2 h2. '
          'Black: king e8, queen d8, rooks a8 h8, bishops c8 f8, knights b8 g8, '
          'pawns a7 b7 c7 d7 e7 f7 g7 h7',
    ),
    (
      '4k3/7p/P7/8/2P5/1Q6/8/Q5K1 w - - 0 1',
      'White: king g1, queens a1 b3, pawns a6 c4. Black: king e8, pawn h7',
    ),
  ]) {
    test(
      'describes $fen',
      () => expect(Board.parseFen(fen.split(' ').first).inWords(_l10n), words),
    );
  }
}
