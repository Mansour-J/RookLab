# Research

What we learned in December 2026 from the two projects that RookLab looks up to, and what it means for
the coming releases. Facts about packages and services change: check them again before building on them.

## Lichess Mobile, as technical reference

Studied: [lichess-org/mobile](https://github.com/lichess-org/mobile) at commit `272c59a`, with its
libraries chessground (`927bb4e`), dartchess (`32f2eb5`), multistockfish, stockfish and lc0.

| What they do | What we do |
| --- | --- |
| dartchess and chessground for the rules and the board | the same |
| Riverpod with providers written by hand | the same |
| `model` may not import `view`, enforced by a test | the same idea, with finer rules |
| Engine in layers: a *transport* that exchanges lines of UCI, an *engine session* on top that keeps track of options and searches, then policy such as time and threads. Tests replace the transport | plan to do the same in Release 2 |
| One engine process at a time, with a budget for memory and threads | plan to do the same |
| `material_ui` instead of the Material library in the SDK | the same |
| freezed for data classes, sqflite for storage | `sqlite3`, which also covers desktops, and needs no generated code |
| Accounts, sockets, push messages, Firebase | not needed |

What the libraries leave to us:

- dartchess does not know repetition or the 50 and 75-move rules. Done in Release 0.
- multistockfish supports Android and iOS only. Desktops need the official Stockfish program as a
  separate process. The plugins that promise more (`stockfish_chess_engine`, `flutter_stockfish_plugin`)
  were still at Stockfish 17.
- chessground takes touches before anything else can, so a scrolling page around a board needs an
  `EagerGestureRecognizer`, as in Lichess Mobile. Our board does not scroll.

## Chessis, as reference for features

[Chessis](https://www.chessis.app/) is an Android app for improving at chess, free with advertising and a
paid version. RookLab offers comparable functionality with its own design, code and texts, and without
anything to pay for. We studied public descriptions, not the app itself, and could not read its Play
Store page.

Its strength is one clear loop: **import a game → get a report → understand the key moments → retry the
mistakes.** That loop is the heart of our Release 3.

| Feature | Our release |
| --- | --- |
| Interactive board, FEN and PGN, move navigation | 1 |
| Stockfish evaluation, best move, several lines | 2 |
| Game report: accuracy, centipawn loss, classified moves, phases of the game | 3 |
| Key moments with an explanation, retrying mistakes | 3 |
| Openings, traps | 4 |
| Playing against the computer, with hints and taking back | 5 |
| Threats, board editor, Chess960, annotated export | 6 |
| Database of games, with search by position | after 1.0 |
| Reading a position from a photo | after 1.0 |

Puzzles and repeating mistakes over time are in our plans, but not in what we read about Chessis.

## Data

| Data | Licence | Remarks |
| --- | --- | --- |
| [Lichess puzzles](https://database.lichess.org/#puzzles) | CC0 | 6,217,718 puzzles, with rating and themes |
| [Lichess openings](https://github.com/lichess-org/chess-openings) | CC0 | names and codes by position |
| [Lichess games](https://database.lichess.org/) | CC0 | could feed an opening explorer that ships with the app |
| Lichess explorer service | | games of masters answer without an account, games of Lichess players do not (401) |

## Chess pieces

Which of the sets in chessground may be shipped, according to
[Lichess's COPYING.md](https://github.com/lichess-org/lila/blob/master/COPYING.md):

- **Free:** cburnett, merida (GPL-2.0-or-later), chessnut (Apache-2.0), fantasy, spatial, celtic (MIT),
  mpchess (GPL-3.0-or-later), rhosgfx (CC0), firi, kiwen-suwi, totoy (CC BY 4.0), shapes (CC BY-SA 4.0),
  letter, pirouetti, pixel (AGPL-3.0-or-later)
- **Not free (non-commercial only):** anarcandy, caliente, california, cardinal, cooke, disguised, dubrovny,
  fresca, gioco, horsey, icpieces, maestro, monarchy, staunty, tatiana, xkcd
- **No clear licence:** alpha, chess7, companion, governor, kosal, leipzig, reillycraig, riohacha,
  shahi-ivory-brown, symmetric
