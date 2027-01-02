# RookLab on Google Play

What the page in the store says, so that a change to it can be reviewed like one to the app. The package is
made with `flutter build appbundle --dart-define=PLAY=true`, which leaves out the app's own updates: Google
Play forbids them. Upload `RookLab-google-play.aab` from the run of CI for the release. It also has the key for the
[statistics](../STATISTICS.md).

- Category: Game, Board
- Website: https://rooklab.mansour.co.nz
- Privacy policy: https://rooklab.mansour.co.nz/privacy.html
- Free, no advertisements, no purchases
- Data safety: this has to be declared as collected. All of it is optional, which for Google includes that it can be
  switched off: everybody can do that with the statistics in the settings, and nobody has to send feedback. It is
  encrypted on its way, and deleted when somebody asks. It is not shared: PostHog and Netlify only keep it for us
  - Statistics, for "Analytics": "Device or other IDs" for the random number, "App interactions" for what is used, "Other
    actions" for games and exercises, and "Diagnostics" for what does not work, the log, the version and the system.
    After version 1.15.1 also "Crash logs", for the errors and crashes in STATISTICS.md. Add it before that version goes
    to Google Play
  - Feedback, for "App functionality": "Other user-generated content" for the message, "Email address" if there is one,
    and "Diagnostics" for the version and the system
  - The name of a player, for "App functionality": "User IDs", because it goes to Lichess or Chess.com to get the games
  - Pictures, books and what is in them stay on the device, so Google does not count them as collected. Android asks for
    no permission either: the camera app takes the photo, and the user picks each file
  - How to ask for that to be deleted: https://rooklab.mansour.co.nz/privacy.html#statistics

## Pictures

[tool/store](../tool/store/README.md) makes them. Google does not want the words "free", "new" or "best" in the feature
graphic, or added words in the pictures for tablets. In the pictures for phones, "free" is only advised against: it can
keep Google from recommending the app with these pictures.

| Phone, in this order | For people who cannot see it |
| --- | --- |
| `threats` | A chess game against Maia, with signs on the board for a mate threat, a hanging rook and a pinned bishop |
| `puzzles` | A solved chess puzzle, mate in three, with the new rating, and Puzzle Storm behind it |
| `bots` | Eight chess bots to choose from, such as Comet, Spark and Mirage, and three chess programs of the past |
| `analysis` | The report on a chess game: a blunder on the board, the better move, a chart of who was winning, and the accuracy |
| `nologin` | The page Today, with puzzles, sets, Streak, Storm, openings, traps and progress. No login or account is needed |
| `coach` | A chess game that has paused after a blunder, and says that it costs the knight on g5 |
| `repeat` | A set of puzzles about forks, pins and skewers, with how many come back on each of the next seven days |
| `boards` | Chessboards in many colours and materials, each with other pieces |

| Tablet | For people who cannot see it |
| --- | --- |
| `tablet-threats` | A chess game against Maia, with signs on the board for threats and a pin, and the moves beside it |
| `tablet-puzzle` | A solved chess puzzle, mate in three, with the new rating beside the board |
| `tablet-bots` | Eight chess bots to choose from, with the rating, the side and the clock for the game |
| `tablet-report` | The report on a chess game: a chart of who was winning, the accuracy and the mistakes of both sides |
| `tablet-analysis` | The analysis board with two pinned knights, and the three best moves that Stockfish has found |
| `tablet-coach` | A chess game that has paused after a blunder, and says that it costs the knight on g5 |

`feature` is the feature graphic: a chessboard with a mate threat and a hanging rook, and "Get better at chess, even
offline".

## Name (30 characters)

RookLab: Chess Analysis

## Short description (80 characters)

Learn from your own chess games with reports, puzzles and human-like opponents

## Full description (4,000 characters)

RookLab helps you to get better at chess with the games you have played. It shows where a game turned, why a move was a mistake, and makes puzzles from the chances you missed.

It is free, without advertisements, purchases or an account. The analysis runs on your own device. The source code is public.

GO THROUGH YOUR GAMES
• Get the games of any player on Lichess or Chess.com, or load PGN files
• A report on every game: accuracy, mistakes and blunders, with a chart of who was winning
• Why was it a mistake? RookLab says what it cost, and what was better
• Try again at the moments that went wrong

SCAN A BOARD
• Turn a photo, a screenshot or a picture from another app into a position
• RookLab marks the squares that it is not sure of, and you correct them beside the picture
• Then analyse it, play on from it, keep it, or send it to a friend
• It happens on your device, as often as you like

READ CHESS BOOKS
• Open a PDF, an ePub or a DjVu: RookLab finds the diagrams, and a tap puts one on a board beside the page
• Write a note on any diagram
• Open PGN files with any number of games, and read them with a board that follows the text
• Let the book turn its own pages, or guess the moves
• Start with a free one, such as Chess Fundamentals by Capablanca

KEEP WHAT YOU WANT TO REMEMBER
• Studies hold openings, positions and games, in folders and with tags
• Train them as cards that come back just before you would forget them
• Make a sheet with exercises to print, with the solutions if you like

PUZZLES FROM YOUR OWN GAMES
• RookLab finds the positions in which you missed a chance, and makes puzzles from them
• You decide which ones to keep
• It works for every player you follow

TRAINING
• 12,000 puzzles from Lichess that fit your strength, and up to 6.2 million more to download
• Puzzle Streak: ever harder puzzles until the first mistake
• Puzzle Storm: as many as you can solve in three minutes
• Woodpecker: your own set of puzzles again and again, faster each time, until you see the answers
• Spaced repetition: each puzzle comes back just before you would forget it
• Openings with the moves that people really play, and the traps to know
• What you or your next opponent plays in every position
• Your own mistakes come back until you know better

PLAY
• Against Stockfish, at any strength
• Against Maia, which learnt from people and makes mistakes like them
• Against eight bots, each with a character of its own: one attacks, one defends, one copies your moves
• With somebody next to you, on one device
• Against three chess programs of the past, the first from 1948
• With a coach: when you blunder, the game pauses, says why, and lets you think again
• With or without a clock, with hints if you like, and with a review afterwards

WHAT YOUR GAMES SAY
• What to work on first: openings, phases of the game, and the mistakes you repeat
• How your play changes over time

BOARD AND ENGINE
• Analysis with Stockfish, with several lines at once
• Variations, comments, arrows, PGN and FEN
• More than 180 boards and 140 sets of pieces, light and dark
• Made for phones and tablets

Most of the app works without the internet. It needs a connection to get games from Lichess and Chess.com, when you look at them, and to download Maia, more puzzles or free books, which it only does when you say so.

RookLab is free software under the GNU General Public License, version 3: https://github.com/Mansour-J/RookLab

RookLab is not affiliated with Lichess, Chess.com, Stockfish or Maia.
