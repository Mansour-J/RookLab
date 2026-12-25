import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';

import '../support/chess.dart';

/// Morphy against the Duke of Brunswick and Count Isouard, as other programs might write it.
const _operaGame = r'''
[Event "Paris"]
[Site "Paris FRA"]
[Date "1858.??.??"]
[Round "?"]
[White "Paul Morphy"]
[Black "Duke Karl / Count Isouard"]
[Result "1-0"]
[Annotator "A \"friend\" of C:\\chess"]

1. e4 e5 2. Nf3 d6 3. d4 Bg4 {This is a weak move already.} 4. dxe5 Bxf3
5. Qxf3 dxe5 6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 (8. Bxf7+ {also wins, but} Qxf7
9. Qxb7 Bc5 (9... Qd7 10. Qxa8) 10. Qxa8 O-O) (8. Qxb7 Qb4+) 8... c6 9. Bg5 b5 $2
10. Nxb5! cxb5 11. Bxb5+ Nbd7 12. O-O-O Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6
15. Bxd7+ Nxd7 16. Qb8+!! Nxb8 17. Rd8# 1-0
''';

Matcher _fails(Object matcher) => throwsA(matcher);

Matcher _isInvalid(PositionProblem problem) =>
    isA<InvalidPosition>().having((e) => e.problem, 'problem', problem);

void main() {
  group('a game', () {
    test('is read with its tags, variations, comments and judgements', () {
      final GameReading(:game, :gamesInText, :firstIllegalMove, :shortenedVariations) = readGame(
        _operaGame,
      );
      expect(gamesInText, 1);
      expect(firstIllegalMove, isNull);
      expect(shortenedVariations, 0);
      expect(game.isAtStart, isTrue);
      expect(game.result, '1-0');
      expect(game.tags, {
        'Event': 'Paris',
        'Site': 'Paris FRA',
        'Date': '1858.??.??',
        'White': 'Paul Morphy',
        'Black': 'Duke Karl / Count Isouard',
        'Result': '1-0',
        'Annotator': r'A "friend" of C:\chess',
      });
      expect(
        game.tree,
        'e4 e5 Nf3 d6 d4 Bg4 dxe5 Bxf3 Qxf3 dxe5 Bc4 Nf6 Qb3 Qe7 '
        'Nc3 (Bxf7+ Qxf7 Qxb7 Bc5 (Qd7 Qxa8) Qxa8 O-O) (Qxb7 Qb4+) c6 Bg5 b5 '
        'Nxb5 cxb5 Bxb5+ Nbd7 O-O-O Rd8 Rxd7 Rxd7 Rd1 Qe6 Bxd7+ Nxd7 Qb8+ Nxb8 Rd8#',
      );
      final line = game.toEnd().moves;
      expect(line[5].comments, ['This is a weak move already.']);
      expect(line[17].glyphs, [2]);
      expect(line[18].glyphs, [1]);
      expect(line[30].glyphs, [3]);
      expect(line[13].children[1].comments, ['also wins, but']);
    });

    for (final (what, text, tree) in [
      ('without tags', '1. e4 e5 2. Nf3', 'e4 e5 Nf3'),
      ('without move numbers', 'e4 e5 Nf3 Nc6', 'e4 e5 Nf3 Nc6'),
      ('without spaces after the numbers', '1.e4 e5 2.Nf3 Nc6', 'e4 e5 Nf3 Nc6'),
      ('with Windows line ends', '[White "A"]\r\n\r\n1. e4 e5\r\n2. Nf3 *\r\n', 'e4 e5 Nf3'),
      ('with a byte order mark', '\ufeff[White "A"]\n\n1. e4 *', 'e4'),
      ('with castling written with zeros', '1. Nf3 d5 2. g3 c5 3. Bg2 Nc6 4. 0-0', null),
      ('with moves as two squares', 'e2e4 e7e5 g1f3', 'e4 e5 Nf3'),
      ('with long notation', '1. e2-e4 e7-e5 2. Ng1-f3 Nb8-c6', 'e4 e5 Nf3 Nc6'),
      ('with pictures of pieces', '1. e4 e5 2. ♘f3 ♞c6 3. ♗b5', 'e4 e5 Nf3 Nc6 Bb5'),
      ('with en passant spelled out', '1. e4 a6 2. e5 d5 3. exd6 e.p. h6', 'e4 a6 e5 d5 exd6 h6'),
      ('with signs after the moves', '1. e4+/= e5 2. Nf3± Nc6=', 'e4 e5 Nf3 Nc6'),
      ('with comments up to the end of the line', '1. e4 ; best\ne5 ;{odd}\n2. Nf3', 'e4 e5 Nf3'),
      ('with lines for other programs', '%hidden d4\n1. e4 e5\n%d4\n2. Nf3', 'e4 e5 Nf3'),
      ('with an unfinished comment', '1. e4 e5 {and then 2. Nf3', 'e4 e5'),
      ('with a stray backslash in a tag', '[Site "C:\\e4 files\\a4"]\n\n1. d4 d5', 'd4 d5'),
      ('with tags on one line', '[White "A"] [Black "B"]\n1. d4', 'd4'),
    ]) {
      test('can be written $what', () {
        final reading = readGame(text);
        expect(reading.firstIllegalMove, isNull);
        expect(reading.gamesInText, 1);
        expect(reading.game.tree, tree ?? endsWith('O-O'));
      });
    }

    test('keeps clock times and other commands in the comments', () {
      const text =
          '[White "A"]\n\n1. e4 { [%eval 0.18] [%clk 0:03:00] } 1... e5 {[%clk 0:02:58.3]} 2. Nf3 {\n'
          '  [%clk 0:02:55] a comment that\n  [%csl Ge5] was wrapped } 2... Nc6';
      final reading = readGame(text);
      expect(reading.gamesInText, 1, reason: 'a wrapped comment does not start a new game');
      expect(reading.game.tree, 'e4 e5 Nf3 Nc6');
      final moves = reading.game.toEnd().moves;
      expect(moves[1].comments, ['[%clk 0:02:58.3]']);
      expect(PgnComment.fromPgn(moves[2].comments.single).clock, const Duration(seconds: 175));
    });

    test('takes the result behind the moves if the tag says nothing', () {
      expect(readGame('1. e4 e5 0-1').game.result, '0-1');
      expect(readGame('[Result "*"]\n\n1. e4 e5 1/2-1/2').game.result, '1/2-1/2');
      expect(readGame('[Result "1-0"]\n\n1. e4 e5 *').game.result, '1-0');
    });

    test('can start with any position', () {
      final game = readGame(
        '[SetUp "1"]\n[FEN "4k3/8/8/8/8/8/4P3/4K3 b - - 3 41"]\n\n41... Kd7 42. e4',
      ).game;
      expect(game.toEnd().moves.map((m) => m.numbered), ['41… Kd7', '42. e4']);
      expect(game.tags, isEmpty, reason: 'the position is not a fact about the game');
      expect(readGame('[SetUp "0"]\n[FEN ""]\n\n1. e4').game.start.position, Chess.initial);
    });

    test('can consist of tags only', () {
      final reading = readGame('[White "A"]\n[Black "B"]\n\n*');
      expect(reading.game.tags, {'White': 'A', 'Black': 'B'});
      expect(reading.game.isAtEnd, isTrue);
    });
  });

  test('of several games the first is read', () {
    final reading = readGame('$_operaGame\n[White "C"]\n\n1. d4 d5 *\n\n[White "D"]\n\n1. c4 *\n');
    expect(reading.gamesInText, 3);
    expect(reading.game.tags['White'], 'Paul Morphy');
    expect(reading.game.toEnd().moves.last.san, 'Rd8#');
  });

  group('an illegal move', () {
    for (final (text, tree, move) in [
      ('1. e4 e5 2. Nf4 Nc6', 'e4 e5', '2. Nf4'),
      ('1. e4 e4', 'e4', '1… e4'),
      ('1. e4 e5 2. -- Nc6', 'e4 e5', '2. --'),
      ('1. Nc3 a6 2. Nf3 a5 3. Nd4 h6 4. Nb5', 'Nc3 a6 Nf3 a5 Nd4 h6', '4. Nb5'),
      ('[FEN "4k3/P7/8/8/8/8/8/4K3 w - - 0 60"]\n\n60. a8', '', '60. a8'),
    ]) {
      test('ends the game before it: $move', () {
        final reading = readGame(text);
        expect(reading.game.tree, tree);
        expect(reading.firstIllegalMove, move);
      });
    }

    test('does not make a variation the main line', () {
      final reading = readGame('1. e4 e5 2. Nf4 (2. Nc3 Nf6) 2... Nc6');
      expect(reading.game.tree, 'e4 e5');
      expect(reading.shortenedVariations, 0, reason: 'the game ends before it');
    });

    test('in a variation shortens that variation only', () {
      final reading = readGame(
        '1. e4 e5 (1... c5 2. -- d6 3. d4) (1... Ke7) (1... e6 2. d4 (2. Qh6 g6) 2... d5) 2. Nf3',
      );
      expect(reading.game.tree, 'e4 e5 (c5) (e6 d4 d5) Nf3');
      expect(reading.firstIllegalMove, isNull);
      expect(reading.shortenedVariations, 3);
    });
  });

  group('is refused', () {
    for (final text in [
      '',
      '  \n',
      'hello',
      '1-0',
      '{just a comment}',
      'https://example.org/chess',
    ]) {
      test('without a move: "${text.trim()}"', () {
        expect(() => readGame(text), _fails(isA<NoGameInText>()));
      });
    }

    for (final (text, word) in [
      ('1. e4 e5 2. Sf3 Sc6', 'Sf3'),
      ('1. d4 d5 2. c4 e6 3. Cc3', 'Cc3'),
      ('1. e4 e5 2. nf3', 'nf3'),
      ('1. d4 (1. Пf3) d5', 'Пf3'),
    ]) {
      test('with letters for the pieces that are not English: $word', () {
        expect(
          () => readGame(text),
          _fails(isA<UnknownNotation>().having((e) => e.word, 'word', word)),
        );
      });
    }

    test('under other rules', () {
      expect(
        () => readGame('[Variant "Atomic"]\n\n1. e4'),
        _fails(isA<UnsupportedVariant>().having((e) => e.name, 'name', 'Atomic')),
      );
      expect(() => readGame('[Variant "Bughouse"]\n\n1. e4'), _fails(isA<UnsupportedVariant>()));
    });

    test('with a wrong position to start from', () {
      expect(
        () => readGame('[FEN "4k3/8/8/8/8/8/8/8 w - - 0 1"]\n\n1. Ke2'),
        _fails(_isInvalid(PositionProblem.kings)),
      );
    });
  });

  group('a position', () {
    const fen = 'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3';

    test('is read', () {
      final reading = readGame(fen);
      expect(reading.game.position.fen, fen);
      expect(reading.game.isAtEnd, isTrue);
      expect(reading.game.tags, isEmpty);
    });

    for (final (what, text) in [
      ('with spaces around it', '\n  $fen \n'),
      ('without the move counters', fen.replaceFirst(' 2 3', '')),
      ('with underscores, as in a web address', fen.replaceAll(' ', '_')),
    ]) {
      test('can be written $what', () {
        final position = readGame(text).game.position;
        expect(position.board.fen, fen.split(' ').first);
        expect(position.castles, positionFrom(fen).castles);
      });
    }

    test('can be only the pieces', () {
      expect(readGame('4k3/8/8/8/8/8/8/4K2R').game.position.fen, '4k3/8/8/8/8/8/8/4K2R w - - 0 1');
    });

    test('may have a check that no move can give', () {
      // Two rooks and a bishop attack the king.
      const impossible = '4k3/8/8/7B/8/8/8/R3R1K1 b - - 0 1';
      expect(readGame(impossible).game.position.isCheck, isTrue);
      const threeCheckers = '4k2R/8/8/7B/8/8/4R3/6K1 b - - 0 1';
      expect(readGame(threeCheckers).game.position.isCheck, isTrue);
    });

    for (final (problem, text) in [
      (PositionProblem.format, '$fen and more'),
      (PositionProblem.board, 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP w KQkq - 0 1'),
      (PositionProblem.board, 'rnbqkbnr/pppppppp/8/8/9/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'),
      (PositionProblem.board, '4k3/8/8/8/8/8/8/4K4 w - - 0 1'),
      (PositionProblem.sideToMove, '4k3/8/8/8/8/8/8/4K3 white - - 0 1'),
      (PositionProblem.castlingRights, '4k3/8/8/8/8/8/8/4K3 w yes - 0 1'),
      (PositionProblem.enPassantSquare, '4k3/8/8/8/8/8/8/4K3 w - e9 0 1'),
      (PositionProblem.moveCounters, '4k3/8/8/8/8/8/8/4K3 w - - many 1'),
      (PositionProblem.moveCounters, '4k3/8/8/8/8/8/8/4K3 w - - 0 -1'),
      (PositionProblem.kings, '8/8/8/8/8/8/8/8 w - - 0 1'),
      (PositionProblem.kings, '4k3/8/8/8/8/8/8/8 w - - 0 1'),
      (PositionProblem.kings, '4k3/8/8/8/8/8/8/3KK3 w - - 0 1'),
      (PositionProblem.oppositeCheck, '4k3/8/8/8/8/8/4Q3/4K3 w - - 0 1'),
      (PositionProblem.pawnsOnLastRank, '4k2P/8/8/8/8/8/8/4K3 w - - 0 1'),
    ]) {
      test('is refused with the reason: ${problem.name} in $text', () {
        expect(() => readGame(text), _fails(_isInvalid(problem)));
      });
    }
  });

  group('writing a game', () {
    test('and reading it again gives the same game', () {
      for (final text in [
        _operaGame,
        r'1. e4 {a} {b} (1. d4 {first} d5 $5 {!}) ({before} 1. c4) 1... e5 2. Nf3',
        '{At the start} 1. e4 e5',
        '[FEN "4k3/8/8/8/8/8/4P3/4K3 b - - 3 41"]\n\n41... Kd7 (41... Ke7) 42. e4 Ke6',
        '[FEN "4k3/8/8/8/8/8/4P3/4K3 b - - 3 41"]\n',
        '[White "A \\"quoted\\" \\\\ name"]\n\n1. e4 {two\nlines}',
      ]) {
        final game = readGame(text).game;
        final written = writePgn(game);
        final again = readGame(written).game;
        _expectSame(again.start, game.start);
        expect(again.tags, {...game.tags, if (game.result != '*') 'Result': game.result});
        expect(writePgn(again), written);
      }
    });

    test('has the seven tags that PGN requires first', () {
      final pgn = writePgn(Game().playAll(['e2e4', 'e7e5']));
      expect(pgn, '''
[Event "?"]
[Site "?"]
[Date "????.??.??"]
[Round "?"]
[White "?"]
[Black "?"]
[Result "*"]

1. e4 e5 *
''');
    });

    test('says how it ended on the board', () {
      final pgn = writePgn(Game().playAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']));
      expect(pgn, contains('[Result "0-1"]'));
      expect(pgn, endsWith('Qh4# 0-1\n'));
    });

    test('includes the position it started from', () {
      const fen = '4k3/8/8/8/8/8/4P3/4K3 b - - 3 41';
      final pgn = writePgn(gameFrom(fen, ['e8d7']));
      expect(pgn, contains('[SetUp "1"]\n[FEN "$fen"]\n'));
      expect(pgn, contains('41... Kd7'));
      expect(pgn, isNot(contains('Variant')));
    });

    test('says so when it can only be castled under the rules of Chess960', () {
      final game = gameFrom('4k3/8/8/8/8/8/8/1KR5 w C - 0 1', ['b1c1']);
      final pgn = writePgn(game);
      expect(pgn, contains('[Variant "Chess960"]'));
      expect(readGame(pgn).game.toEnd().position, game.position);
      expect(writePgn(gameFrom('r3k3/8/8/8/8/8/8/4K2R w Kq - 0 1')), isNot(contains('Variant')));
    });
  });

  test('a game with hundreds of moves or deep variations is no problem', () {
    final long = Game().playAll([for (var i = 0; i < 300; i++) ...knightsOutAndBack]);
    expect(readGame(writePgn(long)).game.toEnd().moves, hasLength(1200));

    // Each variation starts within the one before it, 5000 deep.
    final deep = StringBuffer('Nf3 Nf6');
    for (var i = 0; i < 5000; i++) {
      deep.write(i.isEven ? ' (Nc6 Ng1' : ' (Nc3 Nf6');
    }
    expect(readGame('$deep').game.toEnd().moves, isNotEmpty);
  });

  test('damaged texts never lead to anything but a game or a reason', () {
    final random = Random(1);
    const alphabet = 'abcdefgh12345678KQRBNOx+#=-/(){}[];%\$!?."\\ \n0wPk*';
    final originals = [
      _operaGame,
      'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq e3 2 3',
      '[FEN "4k3/8/8/8/8/8/4P3/4K3 b - - 3 41"]\n\n41... Kd7 (41... Ke7) 42. e4 Ke6',
    ];
    var games = 0;
    for (var i = 0; i < 3000; i++) {
      var text = originals[i % originals.length];
      for (var change = random.nextInt(6); change >= 0; change--) {
        final at = random.nextInt(text.length);
        final end = min(text.length, at + random.nextInt(4));
        final inserted = [
          for (var n = random.nextInt(3); n > 0; n--) alphabet[random.nextInt(alphabet.length)],
        ].join();
        text = text.replaceRange(at, end, inserted);
      }
      try {
        String write(Game game) => writePgn(game).replaceAll(RegExp(r'\s+'), ' ');
        final written = write(readGame(text).game);
        expect(write(readGame(written).game), written, reason: text);
        games++;
      } on GameTextException {
        // The other way it may end.
      }
    }
    expect(games, inInclusiveRange(300, 2700));
  });
}

void _expectSame(GameNode actual, GameNode expected) {
  expect(actual.position, expected.position);
  expect(actual.comments, expected.comments);
  if (actual is MoveNode && expected is MoveNode) {
    expect(actual.move, expected.move);
    expect(actual.san, expected.san);
    expect(actual.glyphs, expected.glyphs);
    expect(actual.startingComments, expected.startingComments);
  }
  expect(actual.children, hasLength(expected.children.length));
  for (var i = 0; i < expected.children.length; i++) {
    _expectSame(actual.children[i], expected.children[i]);
  }
}
