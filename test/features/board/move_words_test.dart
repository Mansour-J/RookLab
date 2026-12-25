import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/move_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';

import '../../support/chess.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  for (final (fen, uci, words) in [
    ('4k3/8/8/8/8/8/4P3/4K3 w - - 0 1', 'e2e4', 'e4'),
    ('4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1', 'e4d5', 'e takes d5'),
    ('4k3/8/8/8/8/8/8/4K1N1 w - - 0 1', 'g1f3', 'knight f3'),
    ('4k3/8/8/8/8/5N2/8/1N2K3 w - - 0 1', 'b1d2', 'knight b d2'),
    ('4k3/R7/8/8/8/8/8/R3K3 w - - 0 1', 'a1a4', 'rook 1 a4'),
    ('4k3/8/8/4p3/8/5N2/8/4K3 w - - 0 1', 'f3e5', 'knight takes e5'),
    ('8/8/1k6/8/4Q2Q/2K5/8/4r2Q w - - 0 1', 'h4e1', 'queen h4 takes e1'),
    ('3qk3/8/8/8/8/8/8/3QK3 w - - 0 1', 'd1d8', 'queen takes d8, check'),
    ('4k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a7a8n', 'a8, promotes to knight'),
    ('1r2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a7b8q', 'a takes b8, promotes to queen, check'),
    ('4k3/8/8/8/8/8/8/4K2R w K - 0 1', 'e1h1', 'castles kingside'),
    ('4k3/8/8/8/8/8/8/R3K3 w Q - 0 1', 'e1a1', 'castles queenside'),
    ('3k4/8/8/8/8/8/8/R3K3 w Q - 0 1', 'e1a1', 'castles queenside, check'),
    ('6k1/5ppp/8/8/8/8/8/R3K3 w - - 0 1', 'a1a8', 'rook a8, checkmate'),
  ]) {
    test('says "$words"', () {
      expect(gameFrom(fen).play(move(uci)).moves.single.inWords(_l10n), words);
    });
  }

  test('tells the number of a move and what is thought of it', () {
    final [first, second] = readGame(r'1. e4!? $14 e5 $139').game.toEnd().moves;
    expect(first.inFullWords(_l10n), '1. e4, interesting move, White is slightly better');
    expect(second.inFullWords(_l10n), '1… e5');
  });

  test('prints what is thought of a move the way chess books do', () {
    for (final (glyphs, signs) in [
      ('', ''),
      (r'$1', '!'),
      (r'$2', '?'),
      (r'$3', '!!'),
      (r'$4', '??'),
      (r'$5', '!?'),
      (r'$6', '?!'),
      (r'$16 $1', '! +/−'),
      (r'$19', ' −+'),
      (r'$146', ' N'),
      (r'$139', ''),
    ]) {
      final game = readGame('1. e4 $glyphs').game.forward();
      expect(game.moves.single.signs, signs, reason: glyphs);
    }
  });
}
