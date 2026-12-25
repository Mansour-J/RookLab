# Changelog

What has changed in each release, for the people who use RookLab. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [0.3.0] - 2026-12-25

### Added

- Analysis with Stockfish 19, which comes with the app and runs on your own device: who is better, in
  numbers and in words, the best move as an arrow on the board, and up to five lines
- Playing a line of the engine up to any of its moves, which adds it to the game as a variation
- A bar next to the board that shows who is better at a glance
- Settings for how far the engine looks ahead, how many lines it shows, and how much of the processor it
  may use. One button lets it look further at a single position
- Keys: Ctrl+E for the engine, Ctrl+B to play its best move

### Changed

- The apps for Windows, macOS and Linux are about 80 MB larger, because they contain Stockfish with its
  full neural network. Phones get a smaller network

## [0.2.1] - 2026-12-25

### Added

- Downloads for Android, Windows, macOS and Linux, and [a web page](https://rooklab.netlify.app) that
  explains how to install them

### Fixed

- The Windows app did not start on a PC without the Visual C++ runtime
- The "½" next to a drawn game was hard to see
- In small windows on a desktop, the move list was too low to show a move
- The Mac window opened smaller than on Windows and Linux

## [0.2.0] - 2026-12-25

The chessboard: Release 1 of the [roadmap](ROADMAP.md).

### Added

- A list of the moves, with variations, comments and signs such as `!?`. Tapping a move goes there
- Stepping through the game, with buttons or the arrow keys
- Playing another move in an earlier position, which starts a variation. A variation can be deleted or made
  the main line
- Undo and redo, for everything that changes the game
- Loading a game (PGN) or a position (FEN), by pasting or typing it. RookLab shows what it found, and
  explains what is wrong if it cannot read it
- Copying the game as PGN, and the position as FEN
- Typing moves, such as `Nf3`, `nf3`, `g1f3` or `0-0`
- Keyboard shortcuts, with a list that opens with F1
- Six board colours, six designs of the pieces, and a choice whether to show coordinates and how fast the
  pieces move
- The game is still there after closing the app
- Screen readers are told the moves and the position in words

### Changed

- "New game" is now in the menu ⋮

### Fixed

- On Android, dragging a piece from the edge of the screen could leave the app

## [0.1.0] - 2026-12-25

The foundation: Release 0 of the [roadmap](ROADMAP.md).

### Added

- A board on which moves can be played for both sides, by dragging or tapping, with a choice of piece
  when a pawn promotes
- Only legal moves are possible, including castling and en passant
- Checkmate, stalemate, insufficient material, fivefold repetition and the 75-move rule end the game.
  Threefold repetition and the 50-move rule are pointed out
- Flipping the board, and starting a new game, which can be undone
- Light and dark themes, following the system or set by hand
- Layouts for phones, tablets and desktops, in both orientations
- An overview of the licences of everything in the app
