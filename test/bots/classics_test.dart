import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/bots/bernstein.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/bots/classics.dart';
import 'package:rooklab/bots/look_ahead.dart';
import 'package:rooklab/bots/sargon.dart';
import 'package:rooklab/bots/stage.dart';
import 'package:rooklab/bots/turochamp.dart';

import '../support/chess.dart';

/// Always the same, so that the values can be compared.
class _NoChance implements Random {
  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;

  @override
  int nextInt(int max) => 0;
}

/// As Morlock writes it: a number, or `#` and `-` for a mate.
Object _written(double value, double unit) => switch (value / unit) {
  > 1e8 => '#',
  < -1e8 => '#-',
  final number => number,
};

Matcher _likeWritten(Object? expected) => switch (expected) {
  final num number => closeTo(number, 0.02 + number.abs() * 1e-5),
  final String mate => equals(mate.startsWith('#-') ? '#-' : '#'),
  _ => fail('Not a value: $expected'),
};

String _uci(Candidate candidate) => candidate.isCastling
    // Morlock moves the king two squares.
    ? '${candidate.move.from.name}${candidate.to.name}'
    : candidate.move.uci;

void main() {
  // Written by Morlock, with tool/classics_reference.
  final reference = (jsonDecode(File('test/bots/classics.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();

  for (final (index, entry) in reference.indexed) {
    final moves = (entry['moves'] as String).split(' ').map(move).toList();
    test('after ${moves.length} moves of random game $index they think what Morlock thinks', () {
      final stage = Stage.after(Chess.initial, moves);
      final Position(:board, :turn) = stage.position;
      expect(Turochamp.valueOf(stage) / 1000, _likeWritten(entry['turochamp']));
      expect(Sargon.valueOf(stage) / 100, _likeWritten(entry['sargon']));
      expect([
        Bernstein.mobility(stage.position, turn),
        Bernstein.control(board, turn, SquareSet.full),
        Bernstein.kingDefence(board, turn),
        Bernstein.material(board, turn),
      ], entry['bernstein']);
      expect(Bernstein.plausibleMoves(stage).map(_uci), entry['plausible']);

      final searches = (entry['searches'] as Map<String, dynamic>)
          .cast<String, Map<String, dynamic>>();
      for (final MapEntry(key: search, value: values) in searches.entries) {
        final [name, depth] = search.split(' ');
        final (LookAhead program, unit) = switch (name) {
          'turochamp' => (Turochamp(_NoChance()), 1000.0),
          'bernstein' => (Bernstein(_NoChance()), 0.01),
          _ => (Sargon(_NoChance())..prepare(stage), 1000.0),
        };
        expect(stage.moves, hasLength(values.length));
        for (final candidate in stage.moves) {
          final value = -program.search(
            stage.play(candidate),
            int.parse(depth) - 1,
            double.negativeInfinity,
            double.infinity,
          );
          expect(
            _written(value, unit),
            _likeWritten(values[_uci(candidate)]),
            reason: '$search moves ahead, ${_uci(candidate)}',
          );
        }
      }
    });
  }

  for (final classic in Classic.values) {
    for (var level = 1; level <= classic.levels; level++) {
      test('${classic.title} sees a mate at level $level', () {
        final chosen = classic.choose(
          positionFrom('6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1'),
          const [],
          level: level,
          random: Random(1),
        );
        expect(chosen, move('a1a8'));
      });
    }

    test('${classic.title} plays a whole game by the rules', () {
      final random = Random(classic.index);
      Position position = Chess.initial;
      final moves = <Move>[];
      while (!position.isGameOver && moves.length < 160) {
        final others = candidatesIn(position);
        final next = moves.length.isEven
            ? classic.choose(Chess.initial, moves, level: 1, random: random)
            : others[random.nextInt(others.length)].move;
        position = position.play(next);
        moves.add(next);
      }
      // Whoever moves at random does not last long.
      expect(position.outcome, Outcome.whiteWins);
    });
  }

  test('Bernstein always begins in the same way', () {
    for (var seed = 0; seed < 5; seed++) {
      final chosen = Classic.bernstein.choose(
        Chess.initial,
        const [],
        level: 1,
        random: Random(seed),
      );
      expect(chosen, move('e2e4'));
    }
  });

  test('Sargon has two first moves, and an answer to each', () {
    Move answerTo(List<Move> moves, int seed) =>
        Classic.sargon.choose(Chess.initial, moves, level: 1, random: Random(seed));
    expect(
      {for (var seed = 0; seed < 20; seed++) answerTo(const [], seed)},
      {move('e2e4'), move('d2d4')},
    );
    expect(answerTo([move('e2e4')], 0), move('e7e5'));
    expect(answerTo([move('d2d4')], 0), move('d7d5'));
    expect(answerTo([move('g1f3')], 0), move('d7d5'));
  });

  test('each level is stronger than the one before', () {
    for (final classic in Classic.values) {
      expect(classic.strengths, hasLength(classic.levels));
      expect(classic.strengths, [...classic.strengths]..sort());
    }
  });

  test('they can be asked in the background', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final chosen = await container.read(classicsProvider)(Classic.sargon, Chess.initial, [
      move('e2e4'),
    ], level: 4);
    expect(chosen, move('e7e5'));
  });
}
