# Roadmap

RookLab is built in releases that are each finished and usable. The order may change as we learn.

A release is finished when:

- everything in its scope works, on phone, tablet and desktop layouts, in both themes
- formatting, static analysis and all tests pass, including the integration test
- the screens have been looked at, not only tested
- the code has been reviewed against [ARCHITECTURE.md](ARCHITECTURE.md), and the documents are up to date
- it has a changelog entry, a commit and a tag

A destination appears in the navigation when its feature is finished. There are no "coming soon"
screens.

| Release | Version | Status |
| --- | --- | --- |
| 0. Foundation | 0.1.0 | done |
| 1. Chessboard | 0.2.0 | next |
| 2. Engine | 0.3.0 | |
| 3. Game analysis | 0.4.0 | |
| 4. Training | 0.5.0 | |
| 5. Play against the computer | 0.6.0 | |
| 6. Advanced features | 0.7.0 | |
| 7. Production readiness | 1.0.0 | |

## Release 1: Chessboard

- Move list, undo and redo, and stepping through the game, also with the arrow keys
- Loading and copying a position as FEN, and a game as PGN
- A choice of board colours and pieces, coordinates on or off, and animation speed
- Moves typed as text, which also makes the board usable with a keyboard or a screen reader
- The game on the board is still there after closing the app
- On Android, dragging a piece from the edge of the board must not trigger the back gesture

*Known:* Android lets an app claim only 200 dp of each edge of the screen for itself, which is about half
the height of the board on a phone. Lichess Mobile claims it too, and hides the system bars to get more.

*Known:* the move list becomes a tree when variations arrive in Release 2, so it should be built as
one. `GameStatus` already takes any sequence of positions.

## Release 2: Engine

- Stockfish analysis of the position on the board: evaluation, best move, several lines
- Adjustable strength: depth or time, number of lines, threads and memory

*Known:* `multistockfish` 0.7.1 runs Stockfish 19 inside the app on Android and iOS, with a small network
built in, so nothing has to be downloaded. It does not support desktops. There the official Stockfish
program can run as a separate process. Both speak UCI, so one interface covers them.

*Risk:* the official desktop binaries are around 77 MB each.

## Release 3: Game analysis

- Importing games from PGN, and a list of analysed games
- A full analysis, with a report: accuracy, average centipawn loss, and moves classified from best to
  blunder
- Key moments with an explanation, and "retry your mistakes"

*Known:* this is where the database comes in. See "Storage" in [ARCHITECTURE.md](ARCHITECTURE.md).

## Release 4: Training

- Puzzles, an opening explorer, opening and trap training
- Mistakes from your own games that come back until you know the answer
- Progress over time

*Known:* the Lichess puzzle database (over 6 million puzzles) and the Lichess list of openings are in
the public domain (CC0). The full puzzle database is too large to ship, so we need a selection.

*Risk:* the Lichess explorer for games of its players needs an account (it answers 401 without one), so
the explorer must work from data that ships with the app.

## Release 5: Play against the computer

- Difficulty levels, time controls, choice of side
- Hints, taking back moves, and feedback on them

## Release 6: Advanced features

- Threats, a board editor, Chess960, more themes
- Annotations, and exporting a game with its analysis

## Release 7: Production readiness

- Signed builds for every platform, and automated releases
- Measured performance, and an accessibility review with screen readers
- Remembering the size and place of the window on desktops
- An iOS launch screen that is dark when the system is. It is always white now

*Risk:* the App Store's terms are widely seen as incompatible with the GPL. Lichess Mobile, which is
under the GPL too, is available there, but its repository mentions no exception that would cover others
who use the same libraries. Before any iOS release we need permission from the authors of dartchess,
chessground and Stockfish, or legal advice.

## Not planned

Accounts, advertising, paid features, telemetry, or anything that needs a server of ours. Synchronising
between devices may come one day, but always as an option.
