import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_finder.dart';
import 'package:rooklab/marks/mark_look.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/marks/marks_on_board.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/marks.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

BoardMarks _marks(String fen, Set<MarkKind> kinds, {String? threat}) {
  final position = positionFrom(fen);
  return boardMarksOf(
    position,
    marksIn(position, kinds),
    _l10n,
    threat: threat == null
        ? null
        : Game(position.withOtherTurn!).play(NormalMove.fromUci(threat)).moves.single,
  );
}

/// The links as `e2e4`.
List<String> _names(Set<BoardLink> links) => [
  for (final (:from, :to, color: _) in links) '${from.name}${to.name}',
];

void main() {
  test('nothing to mark is nothing to draw and nothing to say', () {
    expect(_marks('4k3/8/8/8/8/8/8/4K3 w - - 0 1', MarkKind.values.toSet()), same(BoardMarks.none));
  });

  test('a piece is marked once, however many lines lead through it', () {
    // The knight stands in front of a rook and of a bishop.
    const fen = '3qk3/8/8/q7/3N4/2B5/8/3RK3 w - - 0 1';
    final marks = _marks('3qk3/8/8/r7/1N6/2B5/8/4K3 w - - 0 1', {MarkKind.discoveredAttack});
    expect(marks.signs.keys, [Square.b4]);
    expect(_marks(fen, {MarkKind.discoveredAttack}).signs[Square.d4], hasLength(1));
  });

  test('says each kind of mark once, with its squares', () {
    final marks = _marks('3qk3/8/5n2/6B1/8/2N5/8/4K3 w - - 0 1', {
      MarkKind.pin,
      MarkKind.unsupported,
      MarkKind.mobility,
    });
    expect(marks.inWords, contains('Pin: f6 between g5 and d8'));
    expect(marks.inWords, contains('Unsupported piece: '));
    expect(marks.inWords, matches(RegExp(r'Mobility: \w\d \d+(, \w\d \d+)*$')));
    expect(_names(marks.lines), ['g5d8']);
    expect(marks.lines.single.color, MarkKind.pin.color);
    expect(marks.moves, isEmpty);
  });

  test('the number of safe squares is on the sign', () {
    final marks = _marks('4k3/8/8/8/8/8/7P/N3K3 w - - 0 1', {MarkKind.mobility});
    expect(marks.signs[Square.a1]!.single.text, '2');
    expect(marks.inWords, 'Mobility: a1 2');
  });

  test('shows how mate could be given, but not in more than three ways', () {
    final one = _marks('6k1/5ppp/8/8/8/8/8/R5K1 b - - 0 1', {MarkKind.mateThreat});
    expect(_names(one.moves), ['a1a8']);
    expect(one.signs.keys, [Square.g8]);
    expect(one.inWords, 'Mate threat: rook a8, checkmate');

    final many = _marks('7k/8/6K1/8/8/8/8/1RRQ4 b - - 0 1', {MarkKind.mateThreat});
    expect(many.moves, hasLength(3));
    expect(many.signs[Square.h8], hasLength(1));
    expect(', '.allMatches(many.inWords), hasLength(5));
  });

  test('a king that castles goes to where it will be', () {
    final marks = _marks('4R1R1/8/8/8/8/5k2/8/4K2R b K - 0 1', {MarkKind.mateThreat});
    expect(_names(marks.moves), containsAll(['e1g1', 'h1f1']));
    expect(marks.inWords, contains('castles kingside, checkmate'));
  });

  test('the best move of the other side is an arrow, drawn once if it is mate as well', () {
    const fen = '6k1/5ppp/8/8/8/8/8/R5K1 b - - 0 1';
    final marks = _marks(fen, {MarkKind.mateThreat, MarkKind.bestMove}, threat: 'a1a8');
    expect(_names(marks.moves), ['a1a8']);
    expect(marks.inWords, contains('Best move of the other side: rook a8, checkmate'));

    final alone = _marks('4k3/8/8/8/8/8/8/R3K3 b Q - 0 1', {MarkKind.bestMove}, threat: 'e1a1');
    expect(_names(alone.moves), ['e1c1']);
    expect(alone.signs, isEmpty);
  });

  testWidgets('threats are only those of the sides that are asked for', (tester) async {
    storeMarks([MarkKind.mateThreat, MarkKind.bestMove], [MarkPlace.playing]);
    await tester.startApp();
    final container = tester.container();
    // Both sides threaten mate.
    final blackToMove = gameFrom('6k1/1R3ppp/8/3p4/8/8/P2r1PPP/6K1 b - - 0 1');
    final whiteToMove = gameFrom('6k1/1R3ppp/8/3p4/8/8/P2r1PPP/6K1 w - - 0 1');

    Future<List<String>> arrowsOf(Set<Side> sides, Game game) async {
      late BoardMarks marks;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Consumer(
              builder: (context, ref, _) {
                marks = marksOn(context, ref, game, MarkPlace.playing, threatsOf: sides);
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return _names(marks.moves);
    }

    // Then nobody needs the engine either.
    expect(await arrowsOf({}, blackToMove), isEmpty);
    expect(container.read(engineProvider.exists), isFalse);
    // Not now, but after the next move.
    expect(await arrowsOf({Side.black}, blackToMove), isEmpty);
    expect(engine.isSearching, isFalse);
    final started = engine;
    expect(await arrowsOf({Side.black}, whiteToMove), ['d2d1']);
    expect(engine, same(started));
    expect(engine.isSearching, isTrue);

    expect(await arrowsOf({Side.white}, whiteToMove), isEmpty);
    expect(await arrowsOf({Side.white}, blackToMove), ['b7b8']);
    expect(await arrowsOf({...Side.values}, blackToMove), ['b7b8']);
    expect(await arrowsOf({...Side.values}, whiteToMove), ['d2d1']);
  });

  test('every kind has a name, a meaning and a sign of its own', () {
    for (final namesOf in <String Function(MarkKind)>[
      (kind) => kind.title(_l10n),
      (kind) => kind.meaning(_l10n),
      (kind) => '${kind.sign(count: 3).text}${kind.sign(count: 3).icon?.codePoint}',
    ]) {
      expect(MarkKind.values.map(namesOf).toSet(), hasLength(MarkKind.values.length));
    }
    // Two colours, but the sign alone is enough.
    expect(MarkKind.threats.map((kind) => kind.color).toSet(), hasLength(1));
    expect(MarkKind.keyElements.map((kind) => kind.color).toSet(), hasLength(1));
  });
}
