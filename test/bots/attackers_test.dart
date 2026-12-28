import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/bots/attackers.dart';

import '../support/chess.dart';

Attackers _in(String fen) => Attackers(positionFrom(fen).board);

void main() {
  test('pieces also aim from behind each other', () {
    final attackers = _in('3r2k1/8/8/3p4/8/8/3R4/3RQ1K1 w - - 0 1');
    expect(attackers.of(Square.d5, Side.white).squares, [Square.d1, Square.d2]);
    expect(attackers.of(Square.d5, Side.black).squares, [Square.d8]);
  });

  test('a pinned piece aims only at what pins it', () {
    // The bishop pins the knight to its king, so that this does not defend the pawn.
    final attackers = _in('4k3/8/2n5/1B2p3/8/5N2/8/4K3 w - - 0 1');
    expect(attackers.of(Square.e5, Side.black), SquareSet.empty);
    expect(attackers.exchangeOn(Square.e5), -1);
  });

  for (final (what, fen, loss) in [
    ('what nobody attacks is safe', '4k3/8/8/4p3/8/8/8/4K3 w - - 0 1', 0),
    ('what nobody defends is lost', '4k3/8/8/4p3/8/5N2/8/4K3 w - - 0 1', 1),
    ('a queen does not take what a pawn defends', '4k3/8/3p4/4n3/8/8/4Q3/4K3 w - - 0 1', 0),
    ('a pawn takes a knight that a pawn defends', '4k3/8/3p4/4n3/3P4/8/8/4K3 w - - 0 1', 2),
    ('a king does not take what is defended', '4k3/8/3p4/4pK2/8/8/8/8 w - - 0 1', 0),
  ]) {
    test(what, () {
      expect(_in(fen).lossOn(Square.e5), loss);
      expect(_in(fen).exchangeOn(Square.e5), -loss);
    });
  }

  test('one defender is not enough against two, which Sargon does not see', () {
    final attackers = _in('4k3/4r3/8/4n3/8/8/4R3/4RK2 w - - 0 1');
    expect(attackers.lossOn(Square.e5), 3);
    expect(attackers.exchangeOn(Square.e5), 0);
  });
}
