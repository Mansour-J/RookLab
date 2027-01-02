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
| 5. Play against the computer | 0.6.0 | done |
| 6. Games from Lichess and Chess.com, and a calmer look | 0.7.0 | done |
| 7. What your games tell you | 0.8.0 | done |
| 8. Advanced features | 0.9.0 | done |
| 9. Production readiness | 1.0.0 | done |
| 10. Players first | 1.1.0 | done |
| 11. A smaller app | 1.2.0 | done |
| 12. Puzzles without end | 1.3.0 | done |
| 13. Books | 1.4.0 | done |
| 14. Boards and pieces | 1.5.0 | done |
| 15. Free books | 1.6.0 | done |
| 16. Bots | 1.7.0 | done |
| 17. Feedback, and a clearer next step | 1.8.0 | done |
| 18. Coach | 1.9.0 | done |
| 19. Playing against bots | 1.10.0 | done |
| 20. Threats and key elements | 1.10.0 | done |
| 21. Two players, and bot against bot | 1.10.0 | done |
| 22. Engine and reports | 1.10.0 | done |
| 23. Electronic boards | not decided | planned |
| 24. Your openings | 1.10.0 | done |
| 25. Your repertoire | 1.11.0 | done |
| 26. Endgames and better reports | 1.17.0 | planned |
| 27. More engines and boards | 1.18.0 | planned |
| 28. Languages | 1.19.0 | planned |
| 29. Reference games | 1.20.0 | planned |
| 30. Finding your way | 1.12.0 | done |
| 31. Woodpecker | 1.13.0 | done |
| 32. Spaced repetition | 1.14.0 | done |
| 33. Today, and a page for your own games | 1.15.0 | done |
| 34. Scanner, books and studies | 1.16.0 | [in progress](docs/scanner-plan.md) |

## Release 7: What your games tell you

- What the analysed games of the user have in common: what costs them points and what they do well. Every
  number leads to the games behind it, and those can be practised
- Answers to "why?" in the report on a game
- Playing on from any position of a game, against the computer

Much of it follows [BlunderFind](https://github.com/blunderfind/BlunderFind). Left out on purpose: how many
rating points a habit costs, because nobody can know that, and signs that an opponent has cheated, because a
wrong suspicion does harm.

## Release 8: Advanced features

- Threats, a board editor, Chess960, more themes
- Annotations, and exporting a game with its analysis
- A file with everything the user has, to keep it safe or move it to another device

Maia does not play Chess960, because it has only seen ordinary games. The bots do not either.

## Release 9: Production readiness

- Measured performance, with numbers in [ARCHITECTURE.md](ARCHITECTURE.md), and three times faster reading of
  games
- A review of what screen readers are told, and a test that keeps every screen to it
- Remembering the window on desktops
- Saving files on iOS, and a launch screen there that is dark when the system is

## Release 10: Players first

- Games start with a list of players. Each has a page with what their games say, and the games below it
- The pictures that players have on the two sites
- A tab for the moves when playing on a phone
- Wooden sounds of our own, because those that Lichess plays by default have no free licence
- The designs Cburnett, Merida, Kosal, Staunty, Monarchy and Celtic

## Release 11: A smaller app

- Stockfish and Maia are downloaded when they are needed, with a question first, and can be deleted again

## Release 12: Puzzles without end

- Puzzles from the chances that were missed in analysed games, for every player, with a list to decide about them
- Puzzle Streak and Puzzle Storm, with the rules of Lichess
- Large collections of puzzles to download
- Looking for a new version in the settings, and installing it where the system allows that
- The board as a tool that other pages open, instead of a page of its own

Left out on purpose: looking up endgames in a tablebase for the puzzles, because that needs the internet.

## Release 13: Books

- PGN files with many games, to read like a book: a list of contents, the text with its variations, and a board
  that turns the pages
- Turning pages by itself, and guessing the moves
- Colours that suit reading

## Release 14: Boards and pieces

- The boards, borders and pieces of ShareChess, as far as their licences allow it
- A page that shows all of them, next to a board that they are tried on

## Release 15: Free books

- Books that anybody may have, to download from the page with the books
- *Chess Fundamentals* turned from descriptive notation into games and positions that the board can follow
- Telling the user about a new version when the app starts

## Release 16: Bots

- Eight opponents with a character of their own, at many ratings. They choose from what Maia expects of people,
  each to its own taste, and have openings that suit them
- Three programs from the history of computer chess: Turochamp, Bernstein and Sargon

## Release 17: Feedback, and a clearer next step

- Writing to the maker of RookLab, from the app and from the website
- Keeping an unfinished game against the computer, and taking back the removal of a player or an opening
- The next step in sight: after an import, in the report of a game, in the openings and on the training page

## Release 18: Coach

- A game against the computer pauses at a blunder or a missed win, says why, and lets the user take the move back
- Explanations of every move, how good the moves of the computer are, and the evaluation bar
- Games without any help

[docs/feature-plan.md](docs/feature-plan.md) has the details of this release and of the next four.

## Release 19: Playing against bots

- Pre-moves, any clock, a pasted position as the start, and playing on from an earlier move
- Bots that resign and offer draws, and a record against every bot

## Release 20: Threats and key elements

- Undefended pieces, mate threats and discovered attacks on the board, next to the best move of the other side
- Pins, weak and passed pawns, trapped pieces and other things that matter in a position, with an introduction

## Release 21: Two players, and bot against bot

- Two people on one device, with a board or pieces that turn to the one who moves
- Any two opponents against each other

## Release 22: Engine and reports

- Quick and deep reports, saving power, and exact limits for the engine
- On Windows and Linux, tablebases and engines of the user's own

## Release 23: Electronic boards

- Playing, reading and training with the pieces of a real board that is connected to the device

## Release 24: Your openings

- What a player plays in each position, from their own games, and all games in which a position occurred
- Ratings over time, and players with more than one account

[docs/openings-plan.md](docs/openings-plan.md) has the details of this release and of the next five.

## Release 25: Your repertoire

- Your own openings as White and as Black, with a view of what is missing and how much is covered
- Training them position by position, and seeing where a game left them

## Release 26: Endgames and better reports

- The result of every position with up to seven pieces
- Brilliant moves, accuracy in each part of a game, and where it left the book

## Release 27: More engines and boards

- Several engines side by side, games against your own, and tabs on desktops

## Release 28: Languages

- RookLab in more than English

## Release 29: Reference games

- Tournament games to download and search

## Release 30: Finding your way

- Saying who you are when you add a player, one button for everything that is due, and names on buttons
- Advice that leads to the exercise, hints in puzzles, and puzzles from your games without deciding about them first
- Names in the bar of a phone, settings with an index, and pages that use the width of a tablet or a desktop

[docs/ux-plan.md](docs/ux-plan.md) has the details.

## Release 31: Woodpecker

- Sets of puzzles that the user makes from the puzzles of the app or from downloaded ones, mixed or about one theme
- The same set again and again, each cycle faster than the one before, with everything that shows whether it works

[docs/woodpecker-plan.md](docs/woodpecker-plan.md) has the details.

## Release 32: Spaced repetition

- Sets of which each puzzle comes back when it is due, after breaks that follow from how well the user knows it
- A limit to how many are learned at the same time, and a page that shows whether it works
- Sets about several themes, also for Woodpecker

[docs/spaced-repetition-plan.md](docs/spaced-repetition-plan.md) has the details.

## Release 33: Today, and a page for your own games

- A short first page that begins with what is due, and one page for everything about the games of the user
- One page for all sets of puzzles, where a new one needs two taps, and the page of a player with tabs
- Exercises in which the question, the board and the button stay in their places

[docs/ux-review-1.14.0.md](docs/ux-review-1.14.0.md) has the reasons.

## Release 34: Scanner, books and studies

- A chess diagram from a photo, a picture, the clipboard, the screen or a book becomes a position, read on the device
- Books with pages to read, with a board beside the page for each diagram
- Studies: what the user keeps, in folders, with cards that come back
- Sheets with exercises to print

[docs/scanner-plan.md](docs/scanner-plan.md) has the details.

## Later

- Builds that Windows and macOS open without a warning, and an app for iOS. This needs paid accounts
- Listening to the whole app with TalkBack, VoiceOver and Narrator

*Risk:* the App Store's terms are widely seen as incompatible with the GPL. Lichess Mobile, which is
under the GPL too, is available there, but its repository mentions no exception that would cover others
who use the same libraries. Before any iOS release we need permission from the authors of dartchess,
chessground and Stockfish, or legal advice.

## Not planned

Accounts, advertising, paid features, or anything that needs a server of ours. Synchronising between devices may come
one day, but always as an option.
