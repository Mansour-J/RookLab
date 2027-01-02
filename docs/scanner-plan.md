# Release 34: Scanner, books and studies (1.16.0)

Any chess diagram becomes a position to work with: from a photo, a screenshot, the screen, or a book. What is worth keeping
becomes a study, and comes back until it is known. Everything happens on the device. There is no account, no limit and
nothing to pay.

The reference for the features is [Chessvision.ai](https://chessvision.ai/docs/intro), with what it sells as "Membership"
and "eBook Reader subscription". Read on 2027-01-02: its documentation of the browser extension, the mobile app, the eBook
Reader, the library, the bots and the tools. We take the ideas, and none of its code, texts, pictures, data or names.

## Where this stands

**This file says what is done.** Whoever finishes something ticks it here, in the same commit. Everything is pushed to the
branch `scanner`, which is pull request #72, a draft until the end.

To go on from another computer or account:

1. `git fetch && git switch scanner`, then `flutter pub get`.
2. Read this file, [ARCHITECTURE.md](../ARCHITECTURE.md) and [CONTRIBUTING.md](../CONTRIBUTING.md).
3. Look for branches that are not merged into `scanner` yet: `scanner-eyes`, `scanner-pictures` and `scanner-reader`. Each
   has a pull request into `scanner` that says how far it is.
4. Take the next open point below.

## The parts

| Part | Folder | Branch |
| --- | --- | --- |
| **Eyes**: finds boards in a picture, and says what is on them | `lib/scanner`, `tool/scanner`, `assets/scanner` | `scanner-eyes` |
| **Pictures**: gets pictures in, lets the user correct and use what was found, and gives positions out as pictures and sheets | `lib/features/scan`, `lib/sheets`, the runners | `scanner-pictures` |
| **Reader**: books as PDF, ePub and DjVu, with diagrams that can be played through | `lib/features/books`, `lib/documents` | `scanner-reader` |
| **Studies**: what the user keeps, with folders, cards and training | `lib/studies`, `lib/features/studies` | `scanner` |

They meet in a few places that exist from the first commit on. Changing one of these concerns everybody, so it happens on
`scanner` and not on the branch of a part:

- `findBoardsProvider` in `lib/scanner/find_boards.dart`: a picture goes in, and the boards come out. Until the eyes are
  there it finds nothing, and tests replace it.
- `openPictureProvider` in `lib/scanner/open_picture.dart`: shows the page that scans a picture, from anywhere in the app.
- `correctBoardProvider` in `lib/scanner/correct_board.dart`: lets the user correct what was found. Pictures has the page,
  and the reader uses it too.
- `guessSetup` in `lib/scanner/guess_setup.dart`: makes a position of what was found.
- `keepStudiesProvider` in `lib/studies/keep_studies.dart`: keeps positions or games as studies. `studiesProvider` has all
  of them.
- `makeSheetProvider` in `lib/sheets/sheet.dart`: positions go in, and a PDF comes out.
- `openSheetProvider` in `lib/sheets/open_sheet.dart`: positions go in, and the user sees the sheet, changes how it looks,
  and saves it. This is what a button for a sheet should call.
- The tables in the last step of `lib/storage/database.dart`. Until the release, that step may still change.

## Features

### Eyes

- [x] Finds a board anywhere in a picture, also a small one, rotated, or photographed at an angle: more than 99 % of them in
  websites, pages and photos, 98 % of small ones, and 94 % of those turned by any angle
- [x] Finds all boards, for example on a page with six diagrams
- [ ] Reads the pieces in the styles of websites, apps and printed books, also hatched squares and figures in one colour.
  Open, because all 64 squares are right on 91.6 % of the boards on websites and 92.3 % of those on clean pages, and the
  targets are 97 % and 95 %. [How to go on](../tool/scanner/README.md#going-on-with-the-training)
- [x] Says how sure it is of each square, so that the user looks at the right places: that is so for 88 % of the wrong
  squares and 1 % of the right ones
- [x] Says which side is at the bottom, from the coordinates or the pieces: right on 97 to 99 % of the boards
- [x] Guesses whose turn it is, from the squares of the last move if they are marked, or from a check
- [x] Guesses the castling rights from where kings and rooks are
- [x] Is hardly disturbed by arrows, circles, marked squares, coordinates, or a mouse pointer. Each was taken out of the same
  websites: arrows and circles made 7 of 269 boards wrong, marked squares 4 of 380 (and 2 right), coordinates 1 of 265, and a
  pointer 1 of 56
- [ ] Runs in Dart, away from the screen, in less than a second on a PC and about two on a phone. Open, because a page with
  twelve boards takes up to 3.4 s on a laptop, and nobody has measured a phone. One board takes less than half a second
- [x] `tool/scanner` draws the pictures to learn from, trains, measures and writes the file for the app. Anybody can run it
  again
- [x] Measured with pieces and boards it has never seen. The numbers are below

Left out: boards of wood with real pieces. Chessvision cannot read them either.

#### How good they are

Measured with `tool/scanner/measure.py` on 2027-01-02: 300 drawn pictures of each kind, the same ones for each version, with
pieces, boards and fonts that the networks have never seen. What was chosen, such as costs and thresholds, was chosen with
other pieces. Part of all boards on which **all 64 squares** are right:

| | Version 1 | Version 2 | and with rules, and looking again | and with squares that decide together | Target |
| --- | --- | --- | --- | --- | --- |
| Websites and apps | 89.1 % | 90.0 % | 90.7 % | **91.6 %** ± 1.1 | 97 % |
| Pages of books, as in a file | 87.3 % | 90.8 % | 91.3 % | **92.3 %** ± 0.9 | 95 % |
| Pages of books, scanned | 82.5 % | 87.3 % | 89.2 % | **90.9 %** ± 1.0 | |
| Photos of pages | 82.2 % | 84.9 % | 87.0 % | **88.5 %** ± 0.9 | |
| Photos of screens | 77.7 % | 83.8 % | 86.6 % | **86.6 %** ± 1.4 | |
| Websites after JPEG, blur or scaling | 86.1 % | 89.0 % | 90.5 % | **90.0 %** ± 1.1 | |
| Squares of less than 20 pixels | 79.2 % | 85.8 % | 87.7 % | **89.2 %** ± 0.6 | |
| Turned by any angle | 69.6 % | 76.7 % | 86.2 % | **86.4 %** ± 1.7 | |
| Scans with the figures of three real fonts | 60.1 % | 64.4 % | 67.0 % | **68.8 %** ± 1.2 | |
| Boards seen in 300 pictures without any | 22 | 8 | 2 | **2** | |

- The number after ± is one standard error of the difference to version 2. So websites, clean pages and spoilt websites are
  better by little more than the noise, and the rest clearly. Letting squares decide together made spoilt websites worse by
  0.4 ± 0.7, which is noise.
- The fonts on the computer that measures are part of the pictures. The numbers from before, 87.9 % and 84.7 % for version 1,
  are from another one and do not compare with these.
- **Wrong squares that seem sure** (`certainty` of 0.9 or more): 589 of 1872 with version 2, and 170 of 1438 now. The price
  is that about 1 % of the right squares are not sure (3 % with the figures of real fonts), where it was 0.5 % (1.4 %).
  Squares that decide together made 131 right squares wrong and 315 wrong ones right. None of those 131 seems sure.
- **Rare but legal positions**, all 64 squares right with version 2 and now, about 95 boards each: two queens 84 % and 81 %,
  three knights 74 % and 78 %, two bishops on one colour 89 % and 93 %, no king 37 % and 80 %. Two queens is worse by 3
  boards, which is within the noise. On these boards 2 squares that the network had sure and right became wrong, and neither
  seems sure.
- **Impossible positions**, with pieces anywhere, got worse: 41 % of 518 boards, where version 2 had 63 %. Without any rules
  it would be 81 %. A second king or a ninth pawn is read as something else even if the network is sure.
- **Time** on a laptop (Core Ultra 7 255U), compiled as in the app, while other work used part of it: a picture with one
  board takes 0.17 to 0.28 s as before, and 0.34 to 0.46 s if it has to look again. A page with twelve boards took 1.4 to 2.2
  s. It now takes 1.5 to 1.8 s, and 2.5 to 3.4 s if it has to look at some again. Not measured on a phone.
- **Learning further without a graphics card** did not help. Version 2 learned from 80,000 more samples, in 2,500 steps. On
  the same pictures, all 64 squares were right on 0.2 ± 0.3 points more of the boards, as the mean of the nine kinds above.
  Only the figures of real fonts got better by more than twice the noise (68.8 % to 71.4 %, ± 1.1), and photos of pages were
  1.2 ± 0.8 worse. So the app keeps version 2 as it was.
- Real photos, scans and books are not measured.

### Pictures

- [x] Take a photo: Android
- [ ] Take a photo: iOS
- [x] Choose a picture: Android, Windows, Linux
- [ ] Choose a picture: iOS, macOS
- [x] Paste a picture, such as a screenshot: all systems, and on the desktops also what another program has copied
- [x] Drop a picture on the window: Windows, Linux
- [ ] Drop a picture on the window: macOS
- [x] Share a picture from another app to RookLab (Android), and open one with RookLab (macOS)
- [ ] Open a picture with RookLab: iOS
- [x] Scan the screen: a website, a video or another program (Windows; where a system does not allow it, paste does the same)
- [x] Choose among several boards, or draw a box around one
- [x] Keep several boards of a picture as studies at once
- [x] Correct what was found: pieces, whose turn, which side is at the bottom, castling. Squares that are not sure are marked
- [x] The picture stays beside the board while correcting
- [x] Open it on the board, play it against the computer, or keep it as a study. Later ones are in the inbox
- [x] Which games of the user have this position
- [x] Open in Lichess or Chess.com. Look for videos about the opening on YouTube. Each only when the user presses it
- [x] Copy or share as FEN, and share as a picture: with the side to move, from either side
- [x] A sheet with exercises as PDF, from puzzles, games or a PGN file: one to twelve diagrams on a page, with or
      without the names of the players, lines to write on, solutions at the end, and a text at the top and the bottom
- [x] The same from studies and their folders
- [x] Leads from the board, the first page, and the dialog that loads a game

`integration_test/pictures.dart` shows the first ones on the real systems, in CI run 53281311679. Nobody has tried these yet,
because they need a real device and somebody who holds it:

1. iPhone or iPad: take a photo of a diagram, choose a picture from the photos, and open one from Files with RookLab.
2. Mac: drop a picture from the Finder on the window, choose one, and save a backup as a file.
3. Android phone: a photo of a page in a real book. The camera of the emulator never sees a board.
4. Windows: scan the screen with two screens of different scale, and a video in a browser.
5. Linux with Wayland: drop a picture from the file manager. CI has only X11.

### Reader

- [x] Opens books as PDF, ePub and DjVu, beside the PGN files that are on the shelf already
- [x] Finds the diagrams page by page in the background, once for each book, while one reads. Goes on after a break
- [x] A tap on a diagram opens it on a board beside the page (phones: in front of it), with the engine, moves of one's own and
      everything else that the board can do
- [x] Corrects a diagram, and remembers that
- [x] Notes on a diagram. Diagrams with a note look different
- [x] The documents: with the one read last at the top, search by title, pin, rename, remove
- [x] Goes on at the page where one stopped. Zoom, go to a page, contents of the book if it has any, light and dark
- [x] Searches the diagrams of all books: by position, opening, phase of the game, and themes such as a doubled pawn or
      castling on opposite sides. A find opens the book at that page
- [x] Choose diagrams, and keep them as studies, as PGN or as a sheet with exercises, with their notes

### Studies

- [x] A study is a position or a game with variations, comments, arrows and marked squares
- [x] Folders within folders, tags, search, sorting, move, rename, delete with undo
- [x] The inbox has what was kept and not put anywhere yet
- [x] New from the starting position, a FEN, a PGN with one or many games, the board, or a picture
- [x] A game or variation becomes a study, and a variation becomes the main line
- [x] Works out a solution: with the depth, the number of answers and the length that the user chooses
- [x] Opening builder: adds the answers that people play most, and the user says what they play against each
- [x] Cards of three kinds. **Opening**: the user's moves in every position. **Tactic**: the line from the first position, one at
      random or all of them. **Goal**: play against the computer until the goal is reached, such as a won or an equal position
- [x] Cards come back when they are due, like the sets of spaced repetition, and are part of what Today says
- [x] Trains what is due, or the studies and folders that the user chooses, with hints
- [x] Games of one's own against the studies of openings: where one left them, and what the other side played that is not in there
- [x] Saved as PGN, one or several
- [x] Part of the backup

### What RookLab had before

Analysis with Stockfish, threats, openings with names and statistics, repertoires and their training, the openings that
somebody plays, mistakes from one's own games, puzzles from them, and games from Lichess and Chess.com.

### What is left out, and why

| Feature | Why |
| --- | --- |
| Videos that show exactly this position | Needs their collection of 30,000 videos with every position in them. We look for the opening on YouTube instead |
| The extension for browsers | "Scan the screen" does the same for every program, and sharing does it on phones |
| Bots for Reddit, Discord, Telegram and X | Needs a server that always runs, and accounts there |
| The same library on all devices | Needs accounts and a server. The backup takes studies and notes along |

## Before the release

- [ ] Every point above, or a reason here why not
- [x] All tests, in both themes, on phone, tablet and desktop. Looked at, not only tested
- [ ] Tried in the real app on Windows, and on Android in the emulator. CI runs the real app on both, with other programs that
  copy, drop, share and take photos. Open, because nobody has used it by hand yet
- [x] STATISTICS.md and the privacy policy: pictures, books and positions never leave the device
- [x] `store/google-play.md`, if an app needs another permission or answer: it needs none
- [x] README.md, the website, ROADMAP.md, CHANGELOG.md and ARCHITECTURE.md
- [ ] Version 1.16.0
