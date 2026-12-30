import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';

/// A book in which the positions after the given moves have replies, each played in so many games.
OpeningBook bookOf(Map<String, Map<String, int>> replies) => OpeningBook.parse(
  names: '',
  book: [
    for (final MapEntry(key: moves, value: games) in replies.entries)
      '${positionName(moves.isEmpty ? Chess.initial : Opening.gameOf(moves).position)}||'
          '${[for (final MapEntry(key: san, value: count) in games.entries) '$san $count 0 0'].join(',')}',
  ].join('\n'),
);

Repertoire repertoireOf(Side side, String moves) => Repertoire(side, readGame(moves).game);

void main() {
  group('a repertoire', () {
    test('answers a position however it was reached', () {
      final repertoire = repertoireOf(
        Side.white,
        '1. d4 (1. Nf3 d5 2. d4) 1... d5 2. Nf3 Nf6 3. c4 *',
      );
      final other = Opening.gameOf('Nf3 d5 d4 Nf6').position;
      expect(repertoire.answersTo(other).map((move) => move.san), ['c4']);
    });

    test('has the main line first, and each answer once', () {
      final repertoire = repertoireOf(Side.white, '1. e4 (1. d4) (1. e4) *');
      expect(repertoire.answersTo(Chess.initial).map((move) => move.san), ['e4', 'd4']);
    });

    test('has no answer for the other side', () {
      final repertoire = repertoireOf(Side.white, '1. e4 e5 *');
      expect(repertoire.answersTo(Opening.gameOf('e4').position), isEmpty);
    });
  });

  group('the coverage', () {
    final book = bookOf({
      '': {'e4': 60, 'd4': 40},
      'e4': {'e5': 50, 'c5': 30, 'e6': 20},
    });

    test('is what the answered replies add up to', () {
      final coverage = Coverage.of(
        repertoireOf(Side.white, '1. e4 e5 (1... c5 2. Nf3) 2. Nf3 *'),
        book,
        oneIn: 100,
      );
      expect(coverage.covered, closeTo(0.8, 1e-9));
      expect(coverage.gaps.single.moves, ['e4', 'e6']);
      expect(coverage.gaps.single.reach, closeTo(0.2, 1e-9));
    });

    test('has the likeliest gap first', () {
      final coverage = Coverage.of(repertoireOf(Side.white, '1. e4 *'), book, oneIn: 100);
      expect(coverage.covered, closeTo(0, 1e-9));
      expect(coverage.gaps.map((gap) => gap.moves.last), ['e5', 'c5', 'e6']);
    });

    test('is nothing without any move', () {
      final coverage = Coverage.of(Repertoire(Side.white, Game()), book, oneIn: 100);
      expect(coverage.covered, 0);
      expect(coverage.gaps.single.moves, isEmpty);
    });

    test('leaves out what is rarer than the limit', () {
      final repertoire = repertoireOf(Side.white, '1. e4 e5 2. Nf3 *');
      expect(Coverage.of(repertoire, book, oneIn: 4).gaps.map((gap) => gap.moves.last), ['c5']);
      expect(Coverage.of(repertoire, book, oneIn: 3).covered, 1);
    });

    test('begins with the moves of the other side for Black', () {
      final coverage = Coverage.of(repertoireOf(Side.black, '1. e4 e5 *'), book, oneIn: 100);
      expect(coverage.covered, closeTo(0.6, 1e-9));
      expect(coverage.gaps.single.moves, ['d4']);
    });

    test('counts two answers as played equally often', () {
      final coverage = Coverage.of(
        repertoireOf(Side.white, '1. e4 (1. d4) 1... e5 (1... c5 2. Nf3) (1... e6 2. d4) 2. Nf3 *'),
        bookOf({
          'e4': {'e5': 50, 'c5': 30, 'e6': 20},
          'd4': {'d5': 1},
        }),
        oneIn: 100,
      );
      expect(coverage.covered, closeTo(0.5, 1e-9));
      expect(coverage.gaps.single.moves, ['d4', 'd5']);
    });

    test('counts a position once that is reached in two ways', () {
      final coverage = Coverage.of(
        repertoireOf(Side.black, '1. d4 Nf6 (1... d5) 2. c4 e6 *'),
        bookOf({
          '': {'d4': 60, 'c4': 40},
          'd4 Nf6': {'c4': 1},
          'd4 d5': {'c4': 1},
          'c4': {'d4': 1},
        }),
        oneIn: 100,
      );
      // 1. c4 has no answer, and 1. d4 d5 2. c4 has none either.
      expect(coverage.gaps.map((gap) => gap.moves.join(' ')), ['c4', 'd4 d5 c4']);
      expect(coverage.covered, closeTo(0.3, 1e-9));

      final joined = Coverage.of(
        repertoireOf(Side.white, '1. d4 d5 (1... Nf6 2. Nf3) 2. Nf3 *'),
        bookOf({
          'd4': {'d5': 70, 'Nf6': 30},
          'd4 d5 Nf3': {'Nf6': 1},
          'd4 Nf6 Nf3': {'d5': 1},
        }),
        oneIn: 100,
      );
      expect(joined.gaps.single.moves, ['d4', 'd5', 'Nf3', 'Nf6']);
      expect(joined.gaps.single.reach, closeTo(1, 1e-9));
    });

    test('ends although the moves lead in circles', () {
      final coverage = Coverage.of(
        repertoireOf(Side.white, '1. Nf3 Nf6 2. Ng1 Ng8 *'),
        bookOf({
          'Nf3': {'Nf6': 1},
          'Nf3 Nf6 Ng1': {'Ng8': 1},
        }),
        oneIn: 100,
      );
      expect(coverage.covered, 1);
      expect(coverage.gaps, isEmpty);
    });

    test('can begin at a reply', () {
      final repertoire = repertoireOf(Side.white, '1. e4 e5 2. Nf3 *');
      double after(String moves) => Coverage.of(
        repertoire,
        book,
        oneIn: 100,
        from: Opening.gameOf(moves).position,
        reach: 0.5,
      ).covered;
      expect(after('e4 e5'), 1);
      expect(after('e4 c5'), 0);
    });

    test('ends with the game', () {
      final coverage = Coverage.of(
        repertoireOf(Side.black, '1. f3 e5 *'),
        bookOf({
          '': {'f3': 1},
          'f3 e5': {'g4': 1},
        }),
        oneIn: 100,
      );
      expect(coverage.gaps.single.moves, ['f3', 'e5', 'g4']);
      final mate = Coverage.of(
        repertoireOf(Side.black, '1. f3 e5 2. g4 Qh4# *'),
        bookOf({
          '': {'f3': 1},
          'f3 e5': {'g4': 1},
        }),
        oneIn: 100,
      );
      expect(mate.covered, 1);
    });
  });

  group('a departure', () {
    final repertoire = repertoireOf(Side.white, '1. e4 e5 (1... c5 2. Nf3) 2. Nf3 Nc6 3. Bb5 *');
    Departure? of(String moves, [Repertoire? other]) =>
        Departure.of(readGame(moves).game, other ?? repertoire);

    test('is a move of the user that is not in the repertoire', () {
      final departure = of('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 *')!;
      expect(departure.move.numbered, '3. Bc4');
      expect(departure.expected!.san, 'Bb5');
      expect(departure.ply, 5);
      expect(of('1. d4 d5 *')!.expected!.san, 'e4');
    });

    test('is a move of the other side to which there is no answer', () {
      final departure = of('1. e4 c5 2. Nf3 d6 3. d4 *')!;
      expect(departure.move.numbered, '2… d6');
      expect(departure.expected, isNull);
      expect(departure.ply, 4);
    });

    test('is not there while the game follows the repertoire, or never was in it', () {
      expect(of('1. e4 e5 2. Nf3 *'), isNull);
      expect(of('*\n1. e4 *'), isNull);
      expect(of('1. e4 c5 *', repertoireOf(Side.black, '1. d4 Nf6 *')), isNull);
    });

    test('is that from the repertoire which was followed the longest', () {
      SavedRepertoire saved(String name, Side side, String moves) =>
          (id: name, name: name, repertoire: repertoireOf(side, moves));
      final all = [
        saved('short', Side.white, '1. d4 *'),
        saved('long', Side.white, '1. e4 e5 2. Nf3 *'),
        saved('other side', Side.black, '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 *'),
      ];
      final game = readGame('1. e4 e5 2. Nf3 Nc6 3. Bb5 Nf6 *').game;
      expect(departureIn(all, game, Side.white)!.saved.name, 'long');
      expect(departureIn(all, game, Side.black)!.departure.expected!.san, 'a6');
      expect(departureIn(const [], game, Side.black), isNull);
    });
  });

  test('a repertoire of what was played has the usual move, and the replies that came up', () {
    final book = bookOf({
      '': {'e4': 9, 'd4': 5},
      'e4': {'e5': 6, 'c5': 3, 'a6': 2},
      'e4 e5': {'Nf3': 4, 'f4': 2},
      'e4 c5': {'Nf3': 2},
      'd4': {'d5': 5},
    });
    final repertoire = Repertoire.ofPlayed(
      Side.white,
      (position) => book[position]?.moves ?? const [],
    );
    expect(repertoire.lines.map((it) => it.line.map((move) => move.uci).join(' ')), [
      'e2e4 e7e5 g1f3',
      'e2e4',
    ]);
    // Moves that lead in circles come to an end.
    final circle = bookOf({
      '': {'Nf3': 3},
      'Nf3': {'Nf6': 3},
      'Nf3 Nf6': {'Ng1': 3},
      'Nf3 Nf6 Ng1': {'Ng8': 3},
    });
    expect(
      Repertoire.ofPlayed(Side.white, (it) => circle[it]?.moves ?? const []).positions,
      hasLength(2),
    );
  });
}
