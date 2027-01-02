import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rooklab/sheets/paper.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/sheets/sheet_fonts.dart';
import 'package:rooklab/sheets/sheet_page.dart';

import '../support/sheets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(initializeDateFormatting);

  late SheetFonts fonts;
  setUp(() async => fonts = await SheetFonts.load());

  List<SheetEntry> many(int count) => [
    for (var i = 0; i < count; i++) entryOf(i.isEven ? mateInOne : backRank),
  ];

  for (final perPage in SheetOptions.perPageChoices) {
    for (final paper in Paper.values) {
      test('$perPage diagrams fit on a page of ${paper.name}, and nothing covers anything', () {
        final pages = layOut(
          many(perPage + 1),
          fonts,
          options: SheetOptions(
            perPage: perPage,
            showsPlayers: true,
            header: 'For Tuesday',
            footer: 'The chess club',
          ),
          paper: paper,
        );
        expect(pages[0].boards, hasLength(perPage));
        expect(pages[1].boards, hasLength(1));

        final onPaper = Offset.zero & paper.size;
        for (final page in pages) {
          final boards = [for (final board in page.boards) board.rect];
          for (final (index, board) in boards.indexed) {
            expect(onPaper.deflate(30).expandToInclude(board), onPaper.deflate(30));
            // The smallest are a little over three centimetres.
            expect(board.width, greaterThan(90));
            expect(boards.skip(index + 1).any(board.overlaps), isFalse);
          }
          for (final mark in page.marks) {
            switch (mark) {
              case SheetText(:final text, :final start, :final size):
                final rect = Rect.fromLTWH(
                  start.dx,
                  start.dy - size * 0.7,
                  fonts.widthOf(text, size),
                  size * 0.7,
                );
                expect(onPaper.contains(rect.topLeft), isTrue, reason: text);
                expect(onPaper.contains(rect.bottomRight), isTrue, reason: text);
                expect(boards.any((board) => board.overlaps(rect)), isFalse, reason: text);
              case SheetLine(:final from, :final to):
                expect(onPaper.contains(from) && onPaper.contains(to), isTrue);
                expect(
                  boards.any((board) => board.overlaps(Rect.fromPoints(from, to).inflate(0.1))),
                  isFalse,
                );
              case SheetBox() || SheetPiece():
            }
          }
        }
      });
    }
  }

  test('An exercise has its number, whose turn it is, and the board', () {
    final page = layOut([entryOf(mateInOne), entryOf(backRank)], fonts).first;
    expect(page.text, contains('1. White to move'));
    expect(page.text, contains('2. Black to move'));
    expect(page.pieces, 32 + 9);
    // The squares for the side to move are beside the boards, at the bottom for White and at the top for Black.
    final turns = [
      for (final mark in page.marks)
        if (mark case SheetBox(:final fill?, :final rect) when rect.width < 8) (fill, rect.top),
    ];
    expect([for (final (fill, _) in turns) fill], [1, 0]);
    expect(turns[0].$2, greaterThan(page.boards[0].rect.center.dy));
    expect(turns[1].$2, lessThan(page.boards[1].rect.center.dy));
  });

  test('A title takes the place of the side to move', () {
    final page = layOut([entryOf(mateInOne, title: 'Scholar’s mate')], fonts).first;
    expect(page.text, contains('1. Scholar’s mate'));
    expect(page.text, isNot(contains('White to move')));
  });

  test('The names of the players are only there if somebody wants them', () {
    String textWith({required bool players}) => layOut(
      [entryOf(mateInOne)],
      fonts,
      options: SheetOptions(showsPlayers: players),
    ).first.text;
    expect(textWith(players: true), contains('Móricz'));
    expect(textWith(players: true), contains('Žilina open'));
    expect(textWith(players: false), isNot(contains('Móricz')));
  });

  test('The board is seen from White, or from the side to move', () {
    Offset kingWith({required bool fromTurn}) => layOut(
      [entryOf('[FEN "k7/8/8/8/8/8/8/K7 b - - 0 1"]\n\n*')],
      fonts,
      options: SheetOptions(isSeenFromTurn: fromTurn),
    ).first.marks.whereType<SheetPiece>().first.square.center;
    // The first piece is the one at the top: the black king on a8, or the white one on a1.
    final left = kingWith(fromTurn: false).dx;
    expect(kingWith(fromTurn: true).dx, greaterThan(left));
  });

  test('There are lines to write on, or larger boards', () {
    final withLines = layOut([entryOf(mateInOne)], fonts).first;
    final without = layOut(
      [entryOf(mateInOne)],
      fonts,
      options: const SheetOptions(hasLines: false),
    ).first;
    expect(withLines.lines, isNotEmpty);
    expect(without.lines, isEmpty);
    expect(without.boards.single.rect.width, greaterThan(withLines.boards.single.rect.width));
  });

  test('The solutions are on pages of their own, with the numbers of the exercises', () {
    final pages = layOut([
      entryOf(mateInOne),
      entryOf('[FEN "8/8/8/8/8/1k6/8/K7 w - - 0 1"]\n\n*'),
      entryOf(backRank),
    ], fonts);
    expect(pages, hasLength(2));
    expect(pages.last.boards, isEmpty);
    expect(pages.last.text, startsWith('Solutions 1. 4. ♛xf7# 3. Look'));

    final without = layOut(
      [entryOf(mateInOne)],
      fonts,
      options: const SheetOptions(hasSolutions: false),
    );
    expect(without, hasLength(1));
  });

  test('Without any solution there is no page for them', () {
    expect(layOut([entryOf('[FEN "8/8/8/8/8/1k6/8/K7 w - - 0 1"]\n\n*')], fonts), hasLength(1));
  });

  test('Many solutions go on in the next column, and on the next page', () {
    final pages = layOut(many(200), fonts, options: const SheetOptions(perPage: 12));
    final solutions = pages.where((page) => page.boards.isEmpty).toList();
    expect(solutions.length, greaterThan(1));
    for (final page in solutions) {
      for (final text in page.marks.whereType<SheetText>()) {
        expect(text.start.dy, lessThan(page.size.height - 30));
      }
    }
    expect(solutions.last.text, contains('200.'));
  });

  test('Every page has the texts at the top and the bottom, and its number', () {
    final pages = layOut(
      many(5),
      fonts,
      options: const SheetOptions(perPage: 4, header: ' Tactics ', footer: 'Club'),
    );
    expect(pages, hasLength(3));
    for (final (index, page) in pages.indexed) {
      expect(page.text, endsWith('Tactics Club ${index + 1} / 3'));
    }
  });

  test('Long texts end in time', () {
    final page = layOut(
      [entryOf(mateInOne, title: 'A very long title ' * 20)],
      fonts,
      options: SheetOptions(perPage: 12, header: 'word ' * 100),
    ).first;
    expect('…'.allMatches(page.text), hasLength(2));
  });

  test('A word that is longer than a line is taken apart', () {
    final address = 'https://example.org/${'a😀' * 80}';
    final pages = layOut([entryOf('{$address} 1. e4 *')], fonts);
    // The signs that are in no font are drawn by the system, each part as a word.
    expect(pages.last.text.replaceAll(' ', ''), contains(address));
  });

  test('A sheet without exercises is an empty page', () {
    expect(layOut(const [], fonts).single.boards, isEmpty);
  });
}
