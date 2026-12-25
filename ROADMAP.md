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
| 1. Chessboard | 0.2.0 | done |
| 2. Engine | 0.3.0 | done |
| 3. Game analysis | 0.4.0 | done |
| 4. Training | 0.5.0 | done |
| 5. Play against the computer | 0.6.0 | next |
| 6. Games from Lichess and Chess.com | 0.7.0 | |
| 7. Advanced features | 0.8.0 | |
| 8. Production readiness | 1.0.0 | |

## Release 5: Play against the computer

- Two kinds of opponent, both running on the device:
  - **Maia**, which plays like people of a certain rating do, mistakes included. All its levels
  - **Stockfish**, from very weak to full strength
- Time controls, choice of side
- Hints, taking back moves, and feedback on them
- A finished game goes to the library, and can be analysed and trained like any other

*To decide first:* which Maia. The [first one](https://github.com/CSSLab/maia-chess) has nine networks, for
ratings from 1100 to 1900, of 1.3 MB each, under the GPL-3.0. [Maia-3](https://github.com/CSSLab/maia3) covers
600 to 2600 with one network, whose smallest recommended version is 21 MB. Its code is under the AGPL-3.0, but
the page of the network names no licence, so we have to ask. Either needs something that runs neural networks
on all our platforms.

## Release 6: Games from Lichess and Chess.com

- Add a player by their name on Lichess or Chess.com, whether that is you or somebody else
- See the list of their games, newest first, with filters for speed, result and side
- Choose games, or all of a period, and analyse them on the device like imported ones
- Fetch only what is new the next time, and never have a game twice
- For your own name, your side is known at once, so your mistakes go straight to training

Both sites offer the games of every player publicly, without a key or signing in:

- Lichess: `/api/games/user/{name}` sends one game per line while it reads them, and `since` leaves out
  the older ones
- Chess.com: `/pub/player/{name}/games/archives` lists the months, and each month is one file. An `ETag` tells
  whether a month has changed. The file of the current month can be an hour behind, but its PGN version is not
- Both: one request at a time, and wait as long as `Retry-After` says when they answer 429

*This changes a promise:* RookLab does not use the internet at all today, and the Android app has no
permission to. From this release it will, but only for this, only when asked, and only to these two sites.
Everything else keeps working offline. The page and the README have to say so in the same release.

## Release 7: Advanced features

- Threats, a board editor, Chess960, more themes
- Training positions of your own choice against the engine
- Annotations, and exporting a game with its analysis

## Release 8: Production readiness

- Builds that Windows and macOS open without a warning, and an app for iOS. This needs paid accounts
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
