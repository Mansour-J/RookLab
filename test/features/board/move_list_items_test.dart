import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/move_list_items.dart';

/// The move list as text: a line for every item, with `[ ]` around variations and `{ }` around
/// comments.
List<String> _list(String pgn) => [
  for (final item in moveListItems(readGame(pgn).game.start))
    switch (item) {
      MoveRow(:final number, :final white, :final black) =>
        '$number. ${white?.san ?? '…'} ${black?.san ?? ''}'.trimRight(),
      CommentItem(:final text) => '{$text}',
      VariationItem(:final parts) => '[${parts.map(_text).join(' ')}]',
    },
];

String _text(VariationPart part) => [
  part.opening,
  switch (part) {
    VariationMove(:final node, :final hasNumber) => hasNumber ? node.numbered : node.san,
    VariationComment(:final text) => '{$text}',
  },
  part.closing,
].join();

void main() {
  test('is empty without moves', () => expect(moveListItems(Game().start), isEmpty));

  test('has a row for each pair of moves', () {
    expect(_list('1. e4 e5 2. Nf3 Nc6 3. Bb5'), ['1. e4 e5', '2. Nf3 Nc6', '3. Bb5']);
  });

  test('starts halfway if the game does', () {
    const fen = 'rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2';
    expect(_list('[FEN "$fen"]\n[SetUp "1"]\n\n2... Nc6 3. Bb5 a6'), ['2. … Nc6', '3. Bb5 a6']);
  });

  test('puts a comment between the moves it is about', () {
    expect(_list('{An old line} 1. e4 {Best by test} e5 2. Nf3 Nc6 {Natural} {and good} 3. Bb5'), [
      '{An old line}',
      '1. e4',
      '{Best by test}',
      '1. … e5',
      '2. Nf3 Nc6',
      '{Natural}',
      '{and good}',
      '3. Bb5',
    ]);
  });

  test('leaves commands for programs out of comments', () {
    expect(_list('1. e4 {[%clk 0:03:00]} e5 {[%eval 0.3] Solid\nand   sound [%clk 0:02:59]}'), [
      '1. e4 e5',
      '{Solid and sound}',
    ]);
  });

  test('puts each variation below the move that it replaces', () {
    expect(_list('1. e4 (1. d4 d5 2. c4) (1. c4) 1... e5 2. Nf3 Nc6 (2... d6)'), [
      '1. e4',
      '[1. d4 d5 2. c4]',
      '[1. c4]',
      '1. … e5',
      '2. Nf3 Nc6',
      '[2… d6]',
    ]);
  });

  test('puts variations of a variation in brackets', () {
    expect(_list('1. e4 (1. d4 d5 (1... Nf6 2. c4 (2. Nf3 g6) 2... g6) 2. c4) 1... e5'), [
      '1. e4',
      '[1. d4 d5 (1… Nf6 2. c4 (2. Nf3 g6) 2… g6) 2. c4]',
      '1. … e5',
    ]);
  });

  test('closes the brackets of variations that end together', () {
    expect(_list('1. e4 (1. d4 d5 (1... Nf6 2. c4 (2. Nf3)))'), [
      '1. e4',
      '[1. d4 d5 (1… Nf6 2. c4 (2. Nf3))]',
    ]);
  });

  test('has comments in variations, and repeats the number of the move after them', () {
    expect(_list('1. e4 ({Or} 1. d4 {solid} d5 (1... f5 {risky}) 2. c4) 1... e5'), [
      '1. e4',
      '[{Or} 1. d4 {solid} 1… d5 (1… f5 {risky}) 2. c4]',
      '1. … e5',
    ]);
  });

  test('has what was written before a variation that became the main line', () {
    final game = readGame('1. e4 ({Or} 1. d4 d5)').game;
    final variation = game.goTo(game.start.children.last).makeMainLine();
    expect(_list(writePgn(variation)), ['{Or}', '1. d4', '[1. e4]', '1. … d5']);
  });
}
