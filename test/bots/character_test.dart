import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/bots/foresight.dart';
import 'package:rooklab/bots/idea.dart';
import 'package:rooklab/bots/openings.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/maia/maia_player.dart';

import '../support/chess.dart';

/// People who play each of these moves with a certain chance, whatever their rating is. Anywhere else they
/// play [otherwise].
Chances _people(Map<String, double> chances, {String? otherwise}) =>
    (positions, {required rating}) {
      final uci = {
        for (final MapEntry(key: uci, value: chance) in chances.entries)
          if (positions.last.isLegal(move(uci))) move(uci) as NormalMove: chance,
      };
      return uci.isNotEmpty ? uci : {move(otherwise!) as NormalMove: 1};
    };

/// How often out of a hundred times [character] plays [uci] in the position after [moves] from [fen].
int _timesThat(
  Character character,
  String uci, {
  String fen = kInitialFEN,
  List<String> moves = const [],
  required Chances people,
}) {
  final game = gameFrom(fen, moves);
  final positions = [game.start.position, for (final node in game.moves) node.position];
  return [
    for (var seed = 0; seed < 100; seed++)
      character.choose(people, positions, rating: 1500, random: Random(seed)),
  ].where((chosen) => chosen == move(uci)).length;
}

void main() {
  group('the openings', () {
    for (final MapEntry(key: character, value: repertoire) in openings.entries) {
      test('of ${character.title} are legal, and known at every move', () {
        for (final (side, lines) in [
          (Side.white, repertoire.asWhite),
          (Side.black, repertoire.asBlack),
        ]) {
          for (final line in lines) {
            Position position = Chess.initial;
            for (final san in line.split(' ')) {
              final next = position.parseSan(san);
              expect(next, isNotNull, reason: '$san in $line');
              if (position.turn == side) {
                expect(movesFrom(position, repertoire), contains(next), reason: '$san in $line');
              }
              position = position.play(next!);
            }
          }
        }
      });
    }

    test('are also known after other moves', () {
      const repertoire = (asWhite: ['d4 d5 c4 e6 Nc3'], asBlack: <String>[]);
      final position = gameFrom(kInitialFEN, ['d2d4', 'e7e6', 'c2c4', 'd7d5']).position;
      expect(movesFrom(position, repertoire), [move('b1c3')]);
    });
  });

  group('what most people do not play is the choice of', () {
    test('Comet, if it is a move of the queen', () {
      final people = _people({'g1f3': 0.8, 'b1c3': 0.15, 'd1g4': 0.05});
      final times = _timesThat(Character.comet, 'd1g4', moves: ['e2e3', 'a7a6'], people: people);
      expect(times, greaterThan(40));
    });

    test('Magnet, if it takes something, even if that costs a little', () {
      final people = _people({'f1c4': 0.8, 'f3e5': 0.2});
      const fen = 'r1bqkbnr/1ppp1ppp/p1n5/4p3/4P3/P4N2/1PPP1PPP/RNBQKB1R w KQkq - 0 4';
      expect(_timesThat(Character.magnet, 'f3e5', fen: fen, people: people), greaterThan(70));
    });

    test('Spark, if it gives check, even if that costs something', () {
      final people = _people({'e1g1': 0.8, 'd3h7': 0.2});
      const fen = 'r1bq1rk1/ppp2ppp/8/8/8/3B4/PPP2PPP/R2QK2R w KQ - 0 12';
      expect(_timesThat(Character.spark, 'd3h7', fen: fen, people: people), greaterThan(50));
    });

    test('Granite, if it castles', () {
      final people = _people({'d2d4': 0.8, 'e1h1': 0.2});
      const fen = 'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPPBPPP/RNBQK2R w KQkq - 0 4';
      expect(_timesThat(Character.granite, 'e1h1', fen: fen, people: people), greaterThan(60));
    });

    test('Clamp, if it closes the position', () {
      final people = _people({'e4d5': 0.8, 'e4e5': 0.2});
      const fen = 'r1bqkbnr/pp3ppp/2n1p3/2pp4/3PP3/2P5/PP3PPP/RNBQKBNR w KQkq - 0 5';
      expect(_timesThat(Character.clamp, 'e4e5', fen: fen, people: people), greaterThan(60));
    });

    test('Frost, if it exchanges queens', () {
      final people = _people({'e4d3': 0.9, 'e4e5': 0.1});
      const fen = 'r1b1kbnr/ppp2ppp/2np4/4q3/4Q3/2N5/PPPP1PPP/R1B1KBNR w KQkq - 0 6';
      expect(_timesThat(Character.frost, 'e4e5', fen: fen, people: people), greaterThan(60));
    });

    test('Frost, if it offers to exchange queens', () {
      final people = _people({'h2h3': 0.9, 'e2d2': 0.1});
      const fen = 'r1bqkb1r/ppp2ppp/2n2n2/4p3/4P3/2N2N2/PPP1QPPP/R1B1KB1R w KQkq - 0 7';
      expect(_timesThat(Character.frost, 'e2d2', fen: fen, people: people), greaterThan(60));
    });

    test('Echo, if the user has just played it', () {
      final people = _people({'b8c6': 0.9, 'g8f6': 0.1});
      final times = _timesThat(
        Character.echo,
        'g8f6',
        moves: ['e2e4', 'e7e5', 'g1f3'],
        people: people,
      );
      expect(times, greaterThan(50));
    });

    test('Mirage, if people often answer it wrongly', () {
      // After the move of the queen, half of the people do not see that it threatens mate.
      final people = _people({'d2d3': 0.9, 'd1h5': 0.1, 'g8f6': 0.5, 'd8e7': 0.5});
      final times = _timesThat(
        Character.mirage,
        'd1h5',
        moves: ['e2e4', 'e7e5', 'f1c4', 'f8c5'],
        people: people,
      );
      expect(times, greaterThan(60));
    });
  });

  test('Magnet does not give its queen for a pawn', () {
    final people = _people({'g1f3': 0.95, 'd1d5': 0.05});
    const fen = 'rnb1kbnr/ppp2ppp/4p3/3p4/8/8/PPP1PPPP/RNBQKBNR w KQkq - 0 4';
    expect(_timesThat(Character.magnet, 'd1d5', fen: fen, people: people), lessThan(20));
  });

  test('Mirage does not take for a trap what wins by itself', () {
    // Whatever Black answers, the knight is lost.
    final positions = [positionFrom('4k3/8/8/3n4/8/8/8/3RK3 w - - 0 1')];
    final foresight = Foresight(_people({}, otherwise: 'e8e7'), positions, rating: 1500);
    expect(foresight.trapIn(Idea(Outlook(positions.last), move('d1d5') as NormalMove)), 0);
  });

  test('it chooses from the moves of people who make up for its taste', () {
    final asked = <int>[];
    Map<NormalMove, double> people(List<Position> positions, {required int rating}) {
      asked.add(rating);
      return {move('e2e4') as NormalMove: 1};
    }

    final positions = [positionFrom('4k3/8/8/8/8/8/4P3/4K3 w - - 0 1')];
    for (final rating in [Character.ratings.min, Character.ratings.max]) {
      Character.spark.choose(people, positions, rating: rating, random: Random(1));
    }
    final (low, high) = Character.spark.boost;
    expect(asked, [600 + low, 2200 + high]);
  });

  test('all of them play legal moves with the real Maia, in the background', () async {
    final ask = await loadMaia(File('assets/maia/maia3-5m.bin'));
    // Out of every book.
    final game = gameFrom(kInitialFEN, ['a2a4', 'h7h5', 'h2h4', 'a7a5', 'e2e4', 'b7b6']);
    final positions = [game.start.position, for (final node in game.moves) node.position];
    await Future.wait([
      for (final character in Character.values)
        () async {
          final chosen = await ask(positions, rating: 1500, choose: character.choose);
          expect(game.position.isLegal(chosen), isTrue, reason: character.title);
        }(),
    ]);
  });
}
