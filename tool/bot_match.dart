// Lets two bots play each other, to see how strong they are and what their games look like:
//
//     dart --packages=.dart_tool/package_config.json tool/bot_match.dart spark:1500 maia:1500 100
//
// Players are `maia`, the characters and the programs of the past, each with its rating or level. The last
// number says how many games they play. The games go to build/bot_match.pgn, which RookLab can open. They
// stop when one side has far more than the other, unless `to-the-end` follows.
//
// With `dart run` instead, it would first build Stockfish, which this has no use for.
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/bots/stage.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/maia/network.dart';

/// How many games are played at the same time.
final _workers = min(4, max(1, Platform.numberOfProcessors ~/ 4));

typedef _Player = Move Function(List<Position> positions, List<Move> moves);

/// The score is that of the first player.
typedef _Result = ({double score, String pgn});

Future<void> main(List<String> arguments) async {
  final [first, second, games, ...options] = arguments;
  final isToTheEnd = options.contains('to-the-end');
  final results = <_Result>[];
  var next = 0;
  Future<void> work() async {
    while (next < int.parse(games)) {
      final number = next++;
      results.add(await Isolate.run(() => _play(first, second, number, isToTheEnd: isToTheEnd)));
      stdout.write('\r${results.length} of $games games');
    }
  }

  await Future.wait([for (var worker = 0; worker < _workers; worker++) work()]);
  File('build/bot_match.pgn')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(results.map((result) => result.pgn).join('\n'));

  final count = results.length;
  final score = results.fold(0.0, (sum, result) => sum + result.score) / count;
  final spread = results.fold(0.0, (sum, result) => sum + pow(result.score - score, 2)) / count;
  // Nobody is infinitely stronger because of a few games.
  final expected = score.clamp(0.5 / count, 1 - 0.5 / count);
  final difference = 400 * log(expected / (1 - expected)) / ln10;
  final uncertainty = sqrt(spread / count) * 400 / ln10 / (expected * (1 - expected));
  stdout.writeln(
    '\r$first scores ${(100 * score).toStringAsFixed(1)}% against $second in $count games, which is '
    '${difference.round()} ± ${uncertainty.round()} Elo points.',
  );
}

_Player _playerFrom(String text, Random random) {
  final [name, value] = text.split(':');
  final strength = int.parse(value);
  if (Classic.values.asNameMap()[name] case final classic?) {
    return (_, moves) => classic.choose(Chess.initial, moves, level: strength, random: random);
  }
  final maia = Maia(
    MaiaNetwork.read(ByteData.sublistView(File('assets/maia/maia3-5m.bin').readAsBytesSync())),
  );
  final choose = name == 'maia' ? chooseLikePeople : Character.values.byName(name).choose;
  return (positions, _) => choose(maia.chances, positions, rating: strength, random: random);
}

/// The first player is White in every other game.
_Result _play(String first, String second, int number, {required bool isToTheEnd}) {
  final random = Random();
  final isWhite = number.isEven;
  final (white, black) = isWhite ? (first, second) : (second, first);
  final players = {Side.white: _playerFrom(white, random), Side.black: _playerFrom(black, random)};
  final moves = <Move>[];
  final positions = <Position>[Chess.initial];
  final text = StringBuffer();
  var stage = Stage(Chess.initial);
  Outcome? outcome;
  // For how many moves one side has had so much more that the rest is a matter of time.
  var decided = 0;
  while (outcome == null) {
    final position = stage.position;
    if (position.turn == Side.white) text.write('${position.fullmoves}. ');
    final wanted = position.normalizeMove(players[position.turn]!(positions, moves));
    text.write('${position.makeSan(wanted).$2} ');
    stage = stage.play(stage.moves.firstWhere((candidate) => candidate.move == wanted));
    moves.add(wanted);
    positions.add(stage.position);
    final lead = _lead(stage.position.board);
    decided = lead.abs() >= 9 ? decided + 1 : 0;
    outcome = switch (stage) {
      _ when stage.position.isGameOver => stage.position.outcome,
      _ when stage.isDraw || moves.length >= (isToTheEnd ? 600 : 300) => Outcome.draw,
      _ when decided >= 8 && !isToTheEnd => lead > 0 ? Outcome.whiteWins : Outcome.blackWins,
      _ => null,
    };
  }
  final result = Outcome.toPgnString(outcome);
  return (
    score: switch (outcome.winner) {
      null => 0.5,
      final winner => (winner == Side.white) == isWhite ? 1 : 0,
    },
    pgn: '[White "$white"]\n[Black "$black"]\n[Result "$result"]\n\n$text$result\n',
  );
}

/// How much more White has, in pawns.
int _lead(Board board) {
  int valueOf(Side side) {
    final own = board.bySide(side);
    return (own & board.pawns).size +
        3 * (own & (board.knights | board.bishops)).size +
        5 * (own & board.rooks).size +
        9 * (own & board.queens).size;
  }

  return valueOf(Side.white) - valueOf(Side.black);
}
