/// A book with everything that the reader can show: a game with comments and variations, a chapter that is
/// only text, a position to solve, and a game that cannot be read.
const bookPgn = r'''
[Event "The Italian Game"]
[White "Greco, Gioachino"]
[Black "Somebody with quite a long name"]
[Date "1620.??.??"]
[Result "1-0"]
[ECO "C54"]
[Annotator "A friendly author"]

{This is one of the oldest games that we know, and it is still worth knowing.} 1. e4 e5 {[%cal Gg1f3,Gb8c6][%csl Re5] Black takes a share of the centre.}
2. Nf3 (2. Bc4 {is the Bishop's Opening.} Nf6 (2... Bc5 3. Qh5 $5) 3. d3) (2. f4 $5) 2... Nc6 3. Bc4 Bc5 4. c3 Nf6 5. d4 exd4
6. cxd4 Bb4+ 7. Nc3 (7. Bd2 Nxe4 8. -- {would lose a piece.} Nxd2) 7... Nxe4 8. O-O Nxc3 $2 {[#] Too greedy.} 9. bxc3 Bxc3 10. Qb3 Bxa1
11. Bxf7+ Kf8 12. Bg5 $1 $18 1-0

[Event "Chapter 2"]
[White "About pawns"]

{Pawns are the soul of chess. This chapter has no moves.} *

[Event "Exercise"]
[White "White to play and mate"]
[FEN "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"]
[SetUp "1"]

1. Ra8# *

[Event "Something else"]
[Variant "Atomic"]

1. e4 *
''';
