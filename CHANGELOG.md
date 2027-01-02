# Changelog

What has changed in each release, for the people who use RookLab. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- **Scan a board**: a chess diagram from a photo, a picture, the clipboard or another app becomes a position. On Windows
  also whatever is on your screen, such as a video. RookLab marks the squares that it is not sure of, and you correct them
  beside the picture. Then analyse the position, play on from it, or keep it. All diagrams of a page can be kept at once.
  Everything happens on your device, without a limit
- **Share a position**: as a picture, with White or Black at the bottom and whose turn it is, as FEN, or by opening it in
  Lichess or Chess.com. "Share this position" is in the menu of the board. It also finds videos about the opening
- **Books with pages**: read a PDF, an ePub or a DjVu in RookLab. It finds the diagrams while you read, and a tap opens one on a
  board beside the page, with the engine. You can write a note on each, and correct it if it was read wrongly
- **Studies** keep what you want to come back to: a position or a whole game, with your variations, comments and arrows.
  Put them in folders, give them tags, search and sort them. "Keep as a study" is in the menu of the board, and a PGN file
  with many games becomes as many studies. An open study keeps every change by itself
- A study can ask you: for your move in every position of an opening, for the solution from its first position, or to play
  against the computer until you have reached a goal, such as a mate in ten moves or holding a worse position. The cards
  come back when it is time, and Today counts them
- RookLab works out the solution of a position, with as many answers and as many moves as you like
- While you build an opening, a study says which answers people play that you have nothing against yet, and adds them with
  one tap. It also says where your own games have left it
- **Sheets with exercises**: studies, puzzles, games and PGN files become a PDF to print, with one to twelve diagrams on a
  page, lines to write on, and the solutions at the end
- When something goes wrong in RookLab, or it crashes, it tells its maker what kind of error that was and where in the
  code, so that it can be repaired sooner. Never the text of the error, your name or your games. "Count what I use" in
  the settings switches that off too, and the [privacy policy](https://rooklab.mansour.co.nz/privacy.html#statistics) says
  exactly what is sent
- A log goes along with that, and only then: what RookLab did last, such as how far a download got or whether Lichess
  answered. As long as nothing goes wrong, it stays on your device

### Changed

- A new version of RookLab has to be installed before you can go on. On Windows and Linux one press is enough, and
  Android asks you to confirm. Your games and settings stay as they are. Without the internet, the app works as before
- On Android, RookLab says why a new version could not be installed: the device does not allow it, the app comes from
  another source, or the version is not for this device

### Fixed

- On a Mac, backups, games and everything else can be saved as files. The dialog for that did not open before

## [1.15.1] - 2027-01-02

### Fixed

- On phones, a download no longer fails when you turn to another app or the screen goes dark. It waits, and goes on when
  you are back. That also holds for a new version of RookLab
- A download goes on by itself after the connection was lost for a moment
- If RookLab was closed during a download, the page with the downloads says so the next time

### Changed

- The licence says more clearly what others may not do with RookLab: use its name or logo for an app of their own, pretend
  to be the original, or leave out the credit. [NOTICE.md](NOTICE.md) has the terms

## [1.15.0] - 2027-01-01

### Added

- "Learn from your own games", a page for everything about them: your mistakes to repeat, your last game, what to work
  on first, and puzzles from your games. Enter your name on Lichess or Chess.com right there. It looks for new games
  when you open it
- Whoever is new is asked where to start: with a puzzle, a game, an opening, your own games or the board
- After everything that is due, "Start" offers the new puzzles of a set, and the next cycle of Woodpecker
- Progress says which themes are worth practising and which go well, and each of them leads to puzzles about it
- Games can be chosen in a list, to analyse or delete several at once
- The reason for a mistake also says when the best answer threatens mate, or to win a piece that cannot be saved

### Changed

- The first page is called "Today", and is short: what is due comes first, and everything else has one row each
- All sets for Woodpecker and spaced repetition are on one page. A new one needs only two taps, and everything about it
  can still be chosen
- The page of a player starts with the games, by day. What they say, the openings and the ratings are tabs beside them,
  and a filter is for all of them
- In exercises, the question, the board and the button always stay in the same place. On phones, the board is as wide as
  the screen
- Before you ask for a hint, the button says what it costs
- For spaced repetition you choose how much there is to do each day, instead of how many puzzles you learn at the same
  time
- What stands out in your games is said in fewer and plainer words
- "Threats and key elements" has an icon in the settings for while you play, so that it is easier to find
- On tablets, the board for Woodpecker and spaced repetition is as large as for other puzzles

### Fixed

- Going back from a game leads to the exercise that it was opened from, as it was
- Games have the day on which they were played where you are, also when they come from a file
- A second tap on the button of an exercise no longer skips the next one
- Your puzzle rating is shown only once there have been enough puzzles for it to say something
- Long titles of pages are no longer cut off

## [1.14.0] - 2026-12-31

After this update, an older version of RookLab can no longer open your games. If you may want to go back, make a
backup first.

### Added

- Spaced repetition, a new training: each puzzle comes back just before you would forget it, after a few days at first,
  then after weeks, then after months
- Your own sets for it, of 25 to 1,000 puzzles, from the 12,000 of the app or a collection that you have downloaded.
  Mixed or about the themes that you choose
- What is due is part of "Start" on the training page. In the set, you also begin new puzzles, but no more at the same
  time than you want
- A page for each set shows how far you are, what comes back in the next seven days, how much you still know after which
  break, the days on which you trained, and the puzzles that keep slipping
- Options for each set: how much there is to do, how much you want to remember, days off, the order, and what counts as
  quick or slow

### Changed

- A set for Woodpecker can be about several themes, not only one

## [1.13.0] - 2026-12-31

After this update, an older version of RookLab can no longer open your games. If you may want to go back, make a
backup first.

### Added

- Woodpecker, a new training: solve the same set of puzzles again and again, faster each time, until you see the
  answers at once
- Your own sets of 25 to 1,000 puzzles, from the 12,000 of the app or a collection that you have downloaded. Mixed or
  about one theme, and as hard as you like
- A page for each set shows whether it works: how many you solved at once, how long a puzzle took and how that changed
  from cycle to cycle, and the puzzles that do not get better yet
- A plan for each set, with seven cycles, half the time in each and a day of rest in between, unless you choose
  something else

## [1.12.0] - 2026-12-31

### Added

- "Start" on the training page goes through everything that is due today, whatever kind it is
- A hint in puzzles and exercises: first it names the piece, then it shows the move
- Adding a player asks whether that is you. Pages that need your games ask the same instead of staying empty
- Advice about your games has a button to the exercise that helps with it
- In settings, an index with a page for each part. In a wide window they are side by side
- On a phone, the moves of a game in one line below the board while you play
- In books, buttons to the previous and next game, and moves with the wheel of the mouse
- Where you choose the theme of the puzzles, a switch to go on by itself after a solved one
- F1 or ? lists the keys of the page that you are on

### Changed

- Buttons have their names on them, also in the bar at the bottom of a phone
- Puzzles from your own games can be solved as soon as they are found. You leave out those that you do not like, instead
  of approving each of them first
- Pages use the width of a tablet or a desktop: lists in columns, and the players beside their games
- The navigation is narrower on desktops, and gives way to the board on tablets and in small windows

### Fixed

- "This is me" can be taken back: the mistakes from the games of that player are no longer yours to repeat
- Positions of a repertoire that you have deleted no longer count as due
- With more than 20 mistakes to repeat, the training goes on after the first 20
- A puzzle that you missed no longer says that it comes back
- The training page says how many opening traps are due
- An exercise that still waited for the engine could keep it from answering in a game for as long as both were open, so
  that hints did not come and Stockfish did not move
- With large text, what the page says during a game has enough room, and so have the boards on a phone held sideways

## [1.11.1] - 2026-12-30

### Changed

- The statistics also count what you do without a connection. It waits on your device for up to 14 days, until it can be
  sent. If you switch off "Count what I use" in the settings, whatever still waits is deleted. The
  [privacy policy](https://rooklab.mansour.co.nz/privacy.html#statistics) says what is counted

## [1.11.0] - 2026-12-30

After this update, an older version of RookLab can no longer open your games. If you may want to go back, make a
backup first.

### Added

- Your repertoire, on the training page: what you want to play as White and as Black, with all variations
- For each position, what people answer, how often, and how much of it you have an answer to. "Biggest gap" leads to
  the likeliest position without one, and you choose how rare something has to be to need none
- Training for a repertoire: positions come back until you know them, or you play every line from the first move
- Start a repertoire from what you play in your games, from the lines you are learning, from the opening explorer or
  from a PGN file, and save it as a PGN file
- In the report on a game, where you or your opponent left your repertoire

### Changed

- The opening book has 44,500 positions instead of 9,200, from games of November 2026. The download is less than 1 MB
  larger for it

## [1.10.0] - 2026-12-30

After this update, an older version of RookLab can no longer open your games. If you may want to go back, make a
backup first.

### Added

- What somebody plays: a page for you, and for every player that you have added. In each position it shows the moves
  they chose, how often, and how those games ended. For this you can load hundreds of their games, without filling up
  your list
- "Find in my games", in the menu of the board, in a report and in the opening explorer: all games in which a position
  occurred, by any order of moves
- The ratings of a player, as a chart for each speed
- One player with several accounts: join those on Lichess and Chess.com, and see their games together
- Play with somebody next to you: "Two players" on the page for a new game, with names, any clock and Chess960. After
  a move the board can turn, or only the pieces, for a phone that lies between you
- Watch two bots play each other: choose any two, pause them, go on move by move, or let them play faster, with an
  evaluation bar if you like
- Pre-moves in games against the computer: choose your next move while your opponent is thinking. Switch them on
  under "While you play"
- Any clock from 1 to 180 minutes, with up to 60 seconds for each move
- Play from a position (FEN) or a game (PGN) that you paste
- Go back in a game against the computer and make another move, to play on from there
- Offer your opponent a draw. In long and level games, it may offer one itself
- Opponents that resign when all is lost, if you switch that on
- Your record against each opponent. It already counts the games in your library
- Signs on the board for threats and key elements: undefended and trapped pieces, mate threats, discovered attacks,
  pins, weak and passed pawns, and more. Choose what you want to see, and where. All of it is off at first, and two
  introductions show what each of them means
- Quick and deep reports on your games. A deep one finds more and takes longer, and you can ask for it when you have
  seen the quick one. Under "Advanced" in the settings you choose how long each kind takes: by depth, time or nodes
- "Save power" for the engine: one thread, and at most 5 seconds for each position
- "Advanced" in the settings of the engine: a limit of nodes, the exact number of threads and the size of the memory
- On Windows and Linux, a folder with Syzygy tablebases, so that the engine knows how endings with few pieces end
- On Windows and Linux, an engine of your own for the position on the board. Reports, hints and bots stay with
  Stockfish

### Changed

- On the page for a new game you first choose who plays: you against the computer, two players, or two bots
- On desktops, the engine goes on while the window is minimised. You can turn that off
- Practising mistakes is fairer: a move that only seems worse because the report had more time is no longer called
  wrong, and the answer never takes long

### Fixed

- The engine stopped working at a position in which one side has more pieces than any game can give it, such as nine
  pawns. Now RookLab says that it cannot be analysed or played, and the engine goes on with the next one

## [1.9.0] - 2026-12-30

### Added

- A coach in games against the computer: when you blunder or miss a win, the game pauses. An arrow shows the answer
  that makes the move bad, and a sentence says why. Take the move back, look at the best one, or play on. The clock
  stands still meanwhile, and you can turn the pause off right there
- "While you play", in the settings and before each game, has more of this: a pause at mistakes too, what every move
  does, how good the moves of the computer are, and an evaluation bar, with a number if you want one
- Games without help: no hints, no comments and no taking back until the game is over. You choose that before you
  begin

### Fixed

- A download that you cancelled and started again more than once could fail at its end

## [1.8.0] - 2026-12-29

### Added

- Send feedback from the end of the settings: write what you like, what is missing or what does not work, with your
  email address if you want an answer. The version of the app and the name of your system go along, but nothing about
  your games
- Leave a game against the computer for a new one without resigning: "New game" in its menu
- "Undo" after you remove a player, or an opening that you are learning
- "Change the name", if a site has no player with the name that you wrote

### Changed

- A game against the computer that you leave for another is no longer lost. It stays under "Other games", without a
  result
- After an import, RookLab goes to the games that it has imported, and "Other games" has a place in the list of
  players
- "This is me" also counts for games from files
- The insights say why the games are not being analysed any more
- Messages in a wide window no longer cover the buttons beside the board
- A mate on the board is shown as "#", not as a mate in 0
- The report of a game has the button to practise your mistakes directly below the chart, so that it can be seen on
  a phone
- Opening lines are learnt with two buttons above the moves, "White" and "Black", and not only from the menu
- You "keep" the puzzles from your games that you want to train, and "leave out" the others. Before, these were
  called "publish" and "block", although nothing leaves your device. The keys for them are now K and L
- On the training page, the puzzles from your games are only at the top once one of your games is analysed. Until
  then, they are at the end

### Fixed

- On Windows and Linux, an update that came after an interrupted one could delete the only copy of the old files, and
  two windows of RookLab could disturb each other's update
- What a move was worth could be judged by an engine that was interrupted while it was thinking
- RookLab did not always carry on with what you wanted once a download was complete, and when it asked again, it
  showed a problem from the time before
- Games with a dot in their names, such as "Anna vs. Bob", were saved without ".pgn"
- In the editor on small phones, the squares behind the pieces no longer show beside the board when you scroll

## [1.7.1] - 2026-12-28

### Changed

- RookLab starts out dark and blue, on a wooden board with a border and with the Cburnett pieces. Whatever you have
  chosen yourself stays as it is, and everything can be changed in the settings

## [1.7.0] - 2026-12-28

### Added

- Eight bots with a character of their own, at any rating from 600 to 2200. Comet brings out its queen at once,
  Magnet takes whatever it can get, Spark goes for your king, Granite defends and waits, Clamp leaves your pieces
  nowhere to go, Frost exchanges the queens, Mirage sets traps, and Echo copies your moves. Each is good for
  practising something else
- Three chess programs of the past: Turochamp, which Alan Turing worked out on paper in 1948, Bernstein, the first
  that could play a whole game, and Sargon, which won the first tournament for home computers in 1978. They need
  no download

## [1.6.0] - 2026-12-28

### Added

- Free books to download, on the page with your books: *Chess Fundamentals* by Capablanca, with its moves in
  today's notation, the games of *The Blue Book of Chess*, and 99 famous games
- When the app starts, it looks for a new version and tells you if there is one. Update for free, and it leads
  you to the button, or stay on the old version. Without the internet it says nothing. The app from Google Play
  leaves this to Google Play

## [1.5.0] - 2026-12-28

### Added

- 173 boards and 141 sets of pieces from [ShareChess](https://github.com/sharechess/sharechess): wood,
  leather, clouds, grass, gradients and many colours
- A border around the board, which belongs to the board. The coordinates are then on it
- A page for boards and pieces, which shows every choice on a board at once. The boards are in groups, and the
  pieces with their variants. Or let RookLab surprise you

## [1.4.0] - 2026-12-28

### Added

- Books: open PGN files with any number of games, such as books, courses and collections, and read them with a
  board that follows the text. Tap the right or left half of the board for the next or previous move, and swipe
  for another game
- A book opens where you left off. Its contents can be searched, and games can be marked with a star
- The book can turn its own pages, or let you guess the moves
- Files in older encodings, with null moves, with the pieces named in another language, or with damaged games in
  them are read as far as possible. A broken game does no harm to the others
- The colours Slate, which is dark without being black, and Paper
- The boards Marble, Slate, Sand and Cherry

## [1.3.5] - 2026-12-27

### Changed

- On a phone, the report on a game says what there is to say about a move in the list of moves, below that move.
  This leaves more room for the list, the chart and the explanations

## [1.3.4] - 2026-12-27

### Changed

- The web page has moved to https://rooklab.mansour.co.nz. The link to the privacy policy in the settings leads
  there. The old address still works

## [1.3.3] - 2026-12-27

### Fixed

- The screen for a new game no longer turns grey when you switch between Maia and Stockfish

## [1.3.2] - 2026-12-27

### Added

- A link to the privacy policy, at the end of the settings

## [1.3.1] - 2026-12-26

### Added

- A package for Google Play. It leaves updates to Google Play, and is otherwise the same app
- A page that says which data the app uses: https://rooklab.netlify.app/privacy.html

## [1.3.0] - 2026-12-26

### Added

- Puzzles from your analysed games: positions in which you, or any player you follow, missed a chance. Every
  player has a page with two lists. New puzzles wait under "Moderate", where you publish or block them, and
  you train with those under "Published". Afterwards you see what was played, what was better, and the game
- Puzzle Streak: ever harder puzzles until the first mistake. You can skip one move
- Puzzle Storm: as many puzzles as you can solve in three minutes. Right moves in a row win time, mistakes cost
  time
- Many more puzzles from Lichess, if you want them: 100,000, a million, or all 6.2 million. You see the size
  first, and can stop or delete them. The 12,000 that come with the app stay
- Settings → Updates looks for a new version when you press the button. On Windows, Linux and Android the app
  can install it, elsewhere it opens the page with the download. On Android this needs a permission, which
  Android asks you for
- A click or tap on the board that does nothing else removes the arrows and marks that you have drawn. Undo
  brings them back. Notes stay

### Changed

- The board has left the navigation. It opens from your games, your training and the button with the small
  board, and going back leads to where you were. The app now starts with the training
- Import, adding a player and "Other games" are buttons at the top of the Games page

### Fixed

- A piece that you drag stays under the pointer or finger. With the navigation at the side, as on computers and
  tablets, it was drawn too far to the right, and so was the mark on the square below it

## [1.2.0] - 2026-12-26

### Changed

- RookLab is much smaller. Maia is no longer part of it, and neither is Stockfish on Windows and Linux. The app
  asks when you need one of them, downloads it once, and then works without the internet as before
- Under Settings → Downloads you see what you have, can download it ahead of time, and can delete it

If you update from an older version, you download them once too. Your games and settings stay as they are.

## [1.1.0] - 2026-12-26

### Added

- A page for every player: their ratings, what their games have in common, and below it all their games, those
  of the site together with those that you have. One filter is for all of it. It works for anybody, not only
  for you
- The pictures of players on Chess.com, and the small ones that players on Lichess choose for themselves. They
  are kept, so that they are there without the internet too
- Wooden sounds, soft and low, which are now what RookLab plays unless you choose others
- Three designs of the pieces: Kosal, Staunty and Monarchy. The last two are not for commercial use

### Changed

- Games start with the players. Choose one to see what their games say, and then a game. Games from files and
  against the computer are under "Other games"
- On a phone, the moves of a game against the computer have a tab of their own. Swipe to get there
- The download for Android is less than half as large. There is one for the phones of today, one for older ones,
  and still the large one that fits every device
- Games are analysed twenty at a time, from the page of the player. The button for all of them is gone

### Removed

- The designs Chessnut, MPChess and RhosGFX. Who used one of them gets Merida

## [1.0.0] - 2026-12-26

### Added

- The window opens with the size and in the place in which you left it. On Linux only the size is kept

### Changed

- Files with many games are read about three times faster, and so are the games behind your training and
  what your games say
- Screen readers say what is a button, which menu items are on, and what each setting is for. The buttons
  for castling in the board editor are read in words

## [0.9.0] - 2026-12-26

### Added

- Threats: an arrow and a move that show what the other side would do if it were their turn
- A board editor: set up any position with the pieces, who is to move and castling, then look at it or play
  it against the computer. RookLab says what is wrong with an impossible one
- Chess960, on the board and against Stockfish
- Notes and signs such as !? at any move, and arrows and circles on the board: with the right mouse button, or
  in four colours with a finger. All of it stays with the game when you copy it
- The menu of a report copies or saves the game with its analysis: the scores, the signs, and what would have
  been better. Lichess and other programs understand it
- A backup: one file with your games, analyses, training, players and settings. Restoring it adds to what is
  there, so it also brings two devices together
- Five colours for the app

## [0.8.0] - 2026-12-26

### Added

- What your games say: once ten of them are analysed, RookLab shows what costs you the most points, what to
  do about it, and what you do well. Choose by side, speed and time
- Why your moves were mistakes, where the answer hit, which chances you missed, and how often you used,
  missed or allowed a fork, a pin, a skewer or a discovered attack
- Your progress by month, how you play in each part of a game, how much you think before you blunder, and
  your results by opening and by strength of the opponent
- Every number leads to the games behind it, each at the right move, and you can practise them
- "Why?" in the report on a game: what a mistake cost, what was better, why the move was wrong and what the
  other side can do now. After a game that somebody gave up, whether it was time for that
- Arrows in the report for the better move and for the answer to a mistake
- Playing on against the computer from any position of a game

## [0.7.0] - 2026-12-26

### Added

- Games from Lichess and Chess.com: enter the name of any player, choose from their games by speed, result
  and side, and analyse one or many. Say which player is you, and your mistakes go straight to training.
  The players you looked at stay at the top of your games
- What each side is ahead in pieces, during a game, on the board and in reports
- Pieces instead of letters in all moves, which read the same in every language
- Sounds for moves, captures, checks, solved exercises, little time, and the start and end of a game. Choose
  from four sets of Lichess, or turn them off
- Vibration on phones and tablets when you move, choose something, solve an exercise or finish a game, which
  can be turned off too

### Changed

- RookLab can now use the internet, and the Android app asks for permission to. It does so only to load the
  games of a player that you ask for, only from those two sites, and sends only the name
- A calmer look: no more boxes around everything, shorter texts, and on phones a slim navigation bar with
  only icons
- The dark theme is black, which saves power on OLED screens
- The list of games shows how each game ended on the board, who won in colour, and how fast it was
- When you play on a phone, the moves and buttons with names use the room below the board

## [0.6.0] - 2026-12-26

### Added

- Playing against the computer, on your own device. Choose your side, and a clock if you want one
- Maia-3 as an opponent. It plays the way people do, with their mistakes, at any rating from 600 to 2600
- Stockfish as an opponent, on eight levels up to its full strength
- Comments on your moves during the game: how good each one was, and what would have been better
- Hints in two steps: first which piece to look at, then the move
- Taking back moves, which gives you the time back too
- A game that is over goes to your games, where you can analyse it and practise its mistakes. One that is
  not over waits for you, with its clock stopped, also when you close the app

## [0.5.0] - 2026-12-26

### Added

- Puzzles: 12,000 positions from real games, chosen to be as hard as you can handle, on any of 22 themes.
  Your puzzle rating follows how you do
- Your mistakes: the positions in which you went wrong in your own games come back after 1, 3, 7 and 21
  days, until you have found a good move five times in a row
- An opening explorer: what strong players on Lichess play in each position, how those games ended, and
  the names of more than 3,800 openings and variations, which you can search
- Learning openings by heart, as White or as Black. A new line is shown first, and then comes back
  like your mistakes do
- 22 opening traps, with why they work
- A page with your progress: puzzle rating, accuracy in your games, days in a row, themes to work on,
  and what you know by now

## [0.4.0] - 2026-12-25

### Added

- A list of your games. Import any number of them from PGN files or from the clipboard: games that are
  there already are left out, and RookLab says what it could not read
- A report on each game: a chart of who was better, the accuracy and the average centipawn loss of both
  sides, how many inaccuracies, mistakes, blunders and missed chances there were, and the key moments
- An explanation of every move, with the line that the engine would have played instead
- Practising your mistakes: find a better move in the positions where you went wrong. Any good move counts,
  not only the best one
- Tell RookLab once which player you are, and it knows for the games you import later
- "Analyse this game" on the Board screen, and "Open on the board" for a game from the list
- A setting for how deeply whole games are analysed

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
