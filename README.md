# RookLab

A chess app for getting better at chess. Free and open source, without accounts or advertising. It works
offline. It goes online for the games and picture of a player from Lichess or Chess.com, when you look at them, for
the engine, the bots and more puzzles, which you download once, or to send feedback to its maker. When it starts,
it also asks GitHub whether there is a new version of the app. It [counts what you use](STATISTICS.md) unless you
switch that off in the settings, but never sends your name, your games or what you write.

![The board on a desktop](site/img/desktop-engine-2000.webp)

**[Download RookLab](https://rooklab.mansour.co.nz/download.html)** for Android, Windows, macOS or Linux. The
page also says how to install it. [Films](https://rooklab.mansour.co.nz) show what the app does.

RookLab is being built one [release](ROADMAP.md) at a time. **This is what it does today:**

- reports on your own games: where they turned, how accurately you played, and what would have been better
- what your games have in common, or those of any player: what costs points, what goes well, and the games behind
  every number
- any chess diagram as a position to work with: from a photo, a screenshot, your screen on Windows, or a book. It is
  read on your own device, without a limit
- books as PDF, ePub or DjVu: a tap on a diagram opens it on a board beside the page, with the engine
- studies: positions and games that you keep, in folders, with cards that come back until you know them, and solutions
  that the engine works out
- sheets with exercises to print, from your studies, puzzles and games
- games against [Maia](https://www.maiachess.com), which plays like people rated 600 to 2600 do, and against
  Stockfish on eight levels, with clocks, hints, and comments on your moves
- eight bots with a character of their own: one brings out its queen at once, another copies your moves. And three
  chess programs of the past, from the one that Alan Turing worked out on paper in 1948
- your own mistakes as exercises, which come back until you know better
- chess books in PGN to read, with a board that follows the text, and moves to guess. Three free ones to
  download
- puzzles from your own analysed games, made from the chances that you missed
- 12,000 puzzles that adapt to your level, and up to 6.2 million more to download
- Puzzle Streak and Puzzle Storm
- Woodpecker: your own sets of puzzles, solved again and again until you see the answers at once, with charts of how
  much faster you get
- spaced repetition: your own sets of puzzles, of which each comes back just before you would forget it
- an opening explorer, opening lines to learn by heart, and 22 traps
- your own opening repertoire: build it, see where an answer is missing, and train it
- what you or any other player plays in each position, and all games in which a position occurred
- two players on one device, and bots that play each other
- the games of any player on Lichess and Chess.com, to look through and analyse, and any number of games from PGN
  files
- analysis with [Stockfish](https://stockfishchess.org) on your own device: who is better, the best move,
  and up to five lines that you can play on the board
- play through a game for both sides, by dragging, tapping or typing moves
- all the rules, including draws by repetition and the 50 and 75-move rules
- a move list with variations and comments, the pieces that each side is ahead, and undo for every change
- notes, signs and drawings in your games, and any game as a PGN file with its analysis
- the threat in any position, signs for pins, undefended pieces and more, a board editor, and Chess960
- load and copy games as PGN and positions as FEN
- updates from inside the app, on Windows, Linux and Android
- a backup of everything in one file, which can also be added to what is on another device
- more than 180 boards, with or without a border, and more than 140 sets of pieces
- light and black themes in five colours, and layouts for phones, tablets and desktops
- wooden sounds of its own, four sets of sounds from Lichess, and vibration on phones and tablets
- works with a mouse, with fingers or with only a keyboard (press F1 to see the keys), and tells screen
  readers the moves and the position in words

It runs on Android, iOS, Windows, macOS and Linux, and every change is tested on all of them. There is
no download for iOS yet: the [roadmap](ROADMAP.md) says why, under Later.

## Building it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.47 or newer. `flutter doctor` tells
you what else your platform needs.

```sh
flutter pub get
flutter run -d windows    # or macos, linux, or a device from `flutter devices`
```

The app downloads Maia when you first need it, and on Windows and Linux Stockfish too. The first build for
macOS downloads Stockfish, and checks that it is the right file.

## Documentation

- [ROADMAP.md](ROADMAP.md): what comes when, and when a release is finished
- [ARCHITECTURE.md](ARCHITECTURE.md): how the code is organised, and why
- [CONTRIBUTING.md](CONTRIBUTING.md): how to work on it
- [STATISTICS.md](STATISTICS.md): what is counted, and what for
- [CHANGELOG.md](CHANGELOG.md): what has changed
- [docs/research.md](docs/research.md): what we learned from Lichess Mobile and Chessis

## Licence

Copyright © 2026–2027 the RookLab contributors.

RookLab is free software: you can redistribute it and/or modify it under the terms of the GNU General
Public License as published by the Free Software Foundation, either version 3 of the
[licence](LICENSE), or (at your option) any later version. It comes without any warranty.

**The name "RookLab" and its logo are not included.** An app that you make from this source needs a name and an icon of
its own, has to credit RookLab, and has to stay free software with public source code. [NOTICE.md](NOTICE.md) has the
terms, which supplement the licence.

Maia, in `assets/maia` and `lib/maia/network.dart`, and the sounds from Lichess in `assets/sounds` are under the
GNU Affero General Public License, version 3, which the GPL allows us to combine with.

**Some of the artwork is not free software:** the textures of the boards, and some of the pieces, such as Staunty
and Monarchy, are under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/), which does not allow
commercial use. [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) says which. Take them out if you want to sell
RookLab or something made from it.

It builds on the work of others, above all [Lichess](https://github.com/lichess-org). See
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). RookLab is not affiliated with Lichess or Chessis.
