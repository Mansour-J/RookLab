# Architecture

RookLab is one Flutter app in one package. The code is divided by subject, with the parts that know
nothing of each other at the bottom and the app that ties them together at the top.

```
lib/
  main.dart        starts the app
  app/             loading what the first frame needs, the shell around the screens, the routes
  features/
    board/         the Board screen, which other pages open: the game on it, the move list, the commands
    games/         the list of games, importing, players online and their ratings, the report on a game,
                   practising mistakes, the games in which a position occurred, the page about the user's own games
    openings/      the opening explorer, what somebody plays, and building and training a repertoire
    play/          games against the computer, between two people, and between two bots: the choices, the clock,
                   the opponents, hints
    training/      puzzles, puzzles from the user's games, Streak and Storm, Woodpecker, spaced repetition,
                   repeating mistakes and openings, traps, progress
    books/         books to read: the shelf, PGN files with the moves on a board, and pages with diagrams beside it
    scan/          finding a board in a picture, and correcting it
    settings/      the Settings screen
    sheet/         choosing how a sheet with exercises looks, and saving it
    studies/       what the user keeps: the list with its folders, a study, training them
  studies/         positions and games that the user keeps, in folders, and working out their solution
  exercises/       pages on which the user has to find a move, and what to say about moves. Shared by features
  own_puzzles/     puzzles from analysed games: finding them, and what the user has decided about them
  training/        what can be trained, when it comes back, and how it went
  library/         the games that are kept, analysing them, and what follows from an analysis
  documents/       books as PDF, ePub and DjVu: reading the files, where they are kept, and the diagrams in them
  notation/        chess in words and signs: the move list, scores, titles, the evaluation bar, and the dialog
                   that reads a game or a position
  marks/           what is pointed out on a board, such as pins and passed pawns: finding it, naming it, and
                   where the user wants to see it
  scanner/         finding chessboards in a picture, and reading them. Nothing leaves the device for that
  pictures/        getting pictures from the system and giving it some: clipboard, camera, other apps, the screen
  setup/           setting up a position by hand, or correcting one
  share/           giving a position to other people, apps and sites
  sheets/          exercises on paper: where everything is on a page, the same on the screen and in a PDF
  chessboard/      the board, how it looks, and the layout of a board with a panel
  downloads/       what is not part of the app: getting it, asking for it, deleting it
  updates/         a new version of the app itself: finding it, checking it, putting it in place
  statistics/      what is counted, and sending it
  engine/          Stockfish: the connection to it, its answers, the settings, tablebases, and an engine of the
                   user's own
  online/          players on Lichess and Chess.com, and their games. Only this uses the internet, for
                   `downloads`, `updates`, `statistics` and feedback too
  maia/            Maia, which plays like people do: the network, and choosing a move with it
  bots/            opponents with a character of their own, which choose from what Maia expects of people, and
                   three chess programs of the past
  chess/           games, their status, and games and moves as text, on top of dartchess
  signals/         what can be heard and felt: the sounds, the vibration, and their settings
  design/          themes, motion, window sizes, the logo
  storage/         what is kept on the device
  l10n/            the texts, in .arb files
assets/maia/       the network. Not in the build: the app downloads it from here
assets/scanner/    the networks that read chessboards, made by tool/scanner
assets/sounds/     our own sounds, made by tool/make_sounds.dart, and four sets from Lichess
assets/training/   puzzles and the opening book
test/              follows the structure of lib
integration_test/  the real app on a real device
third_party/       chessground, with only freely licensed artwork
tool/              vendoring chessground, downloading Stockfish, choosing puzzles, drawing the app icons,
                   taking screenshots
site/              the website
store/             what the page on Google Play says
```

`android`, `ios`, `linux`, `macos` and `windows` are Flutter's own projects. We changed only what Dart
cannot reach: names, icons, launch screens, the smallest size of a window, how Android goes back, how it
gets a new version of the app, that a page can be opened in the browser, that sounds go along with other music
on iOS, how the Android app is signed, that the Windows app brings its C++ runtime along, and that the Mac app contains
Stockfish.

## Who may use what

| Folder | May use |
| --- | --- |
| `chess` | dartchess. No Flutter |
| `design` | Flutter, Material |
| `storage` | Flutter, Riverpod, `chess`, the plugins it wraps, among them file_selector |
| `signals` | Flutter, Riverpod, flutter_soloud, `storage` |
| `chessboard` | `chess`, `design`, `signals`, `storage`, chessground, Riverpod |
| `documents` | archive, clock, crypto, dartchess, ffi, Flutter, html, path_provider, pdfium_flutter, Riverpod, `chess`, `scanner`, `storage` |
| `downloads` | crypto, path_provider, Material, Riverpod, `l10n`, `online` |
| `updates` | crypto, path_provider, Flutter, Riverpod, `online` |
| `engine` | dartchess, multistockfish, Riverpod, `downloads`, `storage` |
| `maia` | dartchess, Riverpod, `downloads` |
| `bots` | dartchess, Riverpod, `maia` |
| `online` | dartchess, clock, Flutter, Riverpod, `chess`, `storage` |
| `library` | clock, dartchess, Riverpod, sqlite3, `chess`, `downloads`, `engine`, `online`, `storage` |
| `studies` | clock, dartchess, Riverpod, `chess`, `engine`, `storage` |
| `training` | dartchess, Flutter, Riverpod, `chess`, `downloads`, `library`, `storage`, `studies` |
| `insights` | dartchess, Riverpod, `chess`, `engine`, `library`, `storage`, `training` |
| `statistics` | clock, Flutter, Riverpod, `bots`, `design`, `downloads`, `online`, `storage`, `training`, `updates` |
| `own_puzzles` | dartchess, Riverpod, `chess`, `downloads`, `engine`, `insights`, `library`, `online`, `storage`, `training` |
| `notation` | dartchess, Flutter, Material, `chess`, `design`, `engine`, `l10n` |
| `marks` | dartchess, Flutter, Material, Riverpod, `chess`, `chessboard`, `downloads`, `engine`, `insights`, `l10n`, `notation`, `storage` |
| `scanner` | dartchess, Flutter, Riverpod, `chess` |
| `pictures` | file_selector, image_picker, Flutter, Riverpod, `scanner` |
| `setup` | dartchess, Flutter, Material, Riverpod, `chess`, `chessboard`, `design`, `l10n`, `notation` |
| `share` | chessground, dartchess, Flutter, Material, Riverpod, `chess`, `chessboard`, `design`, `l10n`, `notation`, `pictures`, `storage`, `training`, `updates` |
| `sheets` | dartchess, Flutter, Riverpod, pdf, path_parsing, `chess`, `chessboard`, `l10n`, `notation`, `storage` |
| `exercises` | everything that `features` may use, except `storage` |
| `features/*` | all of the above and `l10n`, but **not another feature** |
| `app` | everything |
| `main.dart` | `app` |

`test/architecture_test.dart` enforces this table. When two features need the same thing, it moves
down: to one of the folders below `features`, or to a new one at that level. When one feature leads to
another, it says so with a provider that has no value, such as `openOnBoardProvider`, and
`app/connections.dart` fills it in.

## What happens when a piece is moved

1. `BoardView` gets a position. It asks dartchess for the legal moves and hands them to chessground,
   which lets the user make only those.
2. The move goes to `BoardController`, which plays it on the `Game`. That checks it again, works out its
   notation, and returns a *new* game. Games never change.
3. The controller publishes the new state, and the screen rebuilds. `BoardView` passes the new position
   to chessground, which animates the difference.

The board never changes position by itself, so what is on the screen is always what is in the state.

A typed move takes the same way. `readMove` finds the legal move that the text stands for, and hands it
to the controller.

A board takes a move for later, a pre-move, only if somebody gives it `onPremove`. Only the game against the
computer does. The waiting move is part of that game's state, not of the board.

## Sounds and vibration

`Signals` is the only thing that plays a sound or lets the device vibrate, and it looks at the settings. It is
told what happened, never which sound to play. `BoardView` tells it about moves: when it gets a position that
one move led to, that is a move, a capture or a check, and any other position is only felt. So every board in
the app does the same, whoever made the move. The start and end of a game, little time and solved exercises
come from the code that knows about them. The controls in `design` know nothing of all this: they use
`SelectionFeedback`, which the app connects.

## Games

A `Game` is a tree of positions with a place in it: the position on the board. The first move after a
position continues the line, the others are variations. This is also how PGN sees a game.

The nodes of the tree never change either. A change makes new nodes for the changed position and those
that lead to it, and shares the rest with the game it was made from. So an earlier version of a game
costs next to nothing to keep, which is all that undo needs.

## Games and moves as text

`readGame` takes what people paste: a position in FEN, or a PGN file, of which it reads the first game.
dartchess takes the PGN apart, but it skips what it does not know, and so makes the pawn move `f3` of
the German `Sf3`. That is why we check the text first. The rule is that **nothing gets lost in silence**:
whatever could not be read is reported, before the game replaces the one on the board.

Books are read by the same code, but not in the same way. A file can have a hundred thousand games, and some of
them can be damaged:

- `decodePgn` finds out how the file was written, and `splitPgn` takes it apart, away from the screen. A comment
  without an end does not swallow the next game. Every game is a row in the database, in its own text, and is
  only read when it is opened. So a broken game does no harm to the others.
- `readBookGame` also understands null moves and the letters for the pieces in other languages. A null move is
  no chess move, and an engine does not know it, so such a game goes to the board as the board can read it.
- `bookParagraphs` turns a game into paragraphs. `BookView` can start its list at any of them, because nobody
  knows how high thousands of paragraphs are.

`readMove` compares a text with all the ways to write each legal move. So it needs no rules of its own,
and it knows when a text can mean more than one move.

## The engine

```
AnalysisController   what to ask, what to remember, when to rest       features/board
Engine               one search at a time, and what comes out of it    engine
EngineConnection     lines of text to and from Stockfish               engine
```

- **`EngineConnection`** hides that Stockfish is a library inside the app on phones, and a program of its
  own on desktops. A program ends by itself when the app does, even if the app crashes, because its
  input ends. Tests put a stand-in here, so everything above is tested without an engine.
- **`Engine`** makes sure that an answer belongs to the question. An engine that is told to stop goes on
  talking for a moment, so the next search waits until it has confirmed.
- **Positions with too many pieces** never reach an engine. Stockfish 19 ends itself at a ninth pawn, or at more
  other pieces than pawns could have become, and on phones the app would go with it. `Engine` refuses them with
  `ImpossiblePosition` and goes on working. The rules allow such positions, so the board shows them, and the pages
  say why the engine does not.
- **`AnalysisController`** asks about the position on the board. It remembers what the engine said, by the
  moves that led to a position, so that going back in a game shows it at once.

A search can also be *in the background*. It makes way for any other, and starts again when that is done.
The engine remembers most of what it had found, so little is lost. If more than one waits, the newest is first.
Something in front that is interrupted ends without an answer. Whoever still needs one waits for `Engine.whenFree`
before asking again: otherwise a game and an exercise on another page would interrupt each other for ever.

What the user chooses for the engine is for the position on the board, reports, and puzzles from games. These
ask with `EngineTask.analysis`, which has an `EngineLimit` (a depth, a time, a number of nodes, or several of
them) and uses tablebases. Everything else, such as bots and hints, asks with a limit of its own and without
tablebases, so that it is the same for everybody. `thriftProvider` shortens limits while the app saves power.

Stockfish is told everything that is set, and nobody asks whether it knows it: on phones it is a part of the app,
and lists its options only the first time that it is started there. If it ever says that it does not know one, it
has failed, because it must not go on with something else than the user has chosen.

**An engine of the user's own**, on Windows and Linux, is only told what it says that it knows, within the limits
that it names. Only `boardEngineProvider` uses it, so all reports stay comparable. It is not trusted: it has to
pass a test before it is accepted, it may only name legal moves, and it has a limited time for every answer. If it
breaks a rule, Stockfish takes over until the user tries again.
`engineTroublesProvider` knows what the engine has to do without, and `EngineNotice` tells the user.

## Downloads

Stockfish and Maia are most of the size of the app, and not everybody wants them. So they are downloaded,
except where that is not possible: see [below](#the-engine-is-downloaded-only-where-that-is-possible).

- **`Download`** says what there is. Every file comes from a fixed version, and its size and SHA-256 are in the
  code. `DownloadStore` writes it to a folder of its own, checks it, and gives it its real name only then. So
  whatever is found there is complete and right, even if the app was closed in the middle.
- **`fetchFile`** in `online` goes on where it was when the connection is lost in the middle. Android and iOS close the
  connections of an app a few seconds after the user has turned to another one, or the screen has gone dark. So it
  waits until they are back, and then gets the rest. New versions of the app arrive in the same way.
- **`Downloads`** knows the state of each: part of the app, there, on its way, or missing, and why. If the app was
  closed in the middle, that is the reason at the next start, and the download begins anew.
- **`WantedDownloads`** is how the rest of the app asks. `engineProvider` and `maiaProvider` wait in there when
  their file is missing, so whatever uses them asks the user without knowing about it, and goes on by itself
  when the file is there. If the user says no, they fail with a `MissingDownload`, and the place that needed it
  offers the download. `DownloadPrompt`, around all screens, shows the question.

A game against the computer asks before it begins, so that no clock runs meanwhile. Before a file is deleted,
whoever uses it is told, because Windows does not delete a program that runs.

Scores are turned around as soon as they are read: in the app they are always seen from White's side.

The engine runs only while someone watches `engineProvider`. While another screen is open it rests, and on
phones also while the app is hidden. In a hidden window it goes on, if the user does not mind. It leaves half
of the processor alone unless the user decides otherwise.

### Puzzle databases

They are downloads like the others, but nobody has to have one. `tool/build_puzzle_files.py` makes them from
the database of Lichess, which is one file that is packed with Zstandard. Dart cannot read that, and searching
six million lines of text would take too long. The files of RookLab are SQLite databases packed with gzip, which
`DownloadStore` unpacks while they arrive.

- The puzzles are numbered in the order of their ratings. A table says where each rating begins, and another
  has the places of each theme within a rating. So `choosePuzzles` only draws a number and looks it up. That
  takes about a millisecond, whatever the size of the file.
- **`PuzzleSource`** is all that the training knows. `puzzleSourceProvider` has the collection that the user has
  chosen, or the puzzles of the app if it is not there, or cannot be read. `puzzlesOfProvider` has those of any
  collection, for a page that lets the user choose one only for itself.
- For a newer version, change the name of the folder, the size and the checksum in `download.dart`. The older
  file is used until the newer one has arrived, because its folder begins with `olderFolders`. The content of the
  file may gain themes that the app does not know, but not another structure: that needs another name.

### Free books

`FreeBook` in `features/books` lists them, with their sizes and checksums. They are small, so they do not go
through `Downloads`: `getSmallFile` gets and checks one in memory, and `BookShelf` adds it like any other file.
From then on it belongs to the user, and can be renamed or removed.

`tool/build_books.py` makes the files. It takes a move in descriptive notation only if exactly one legal move fits
it, or if the rest of the game leaves only one, and otherwise stops. Lines in the notes that do not fit the position stay as
they were printed. The files are in a release of their own, which must stay, and must not be the latest one.

## Updates

```
UpdatePrompt       looks when the app starts, and locks it               app
UpdateSteps        what the user sees                                    features/settings
Updates            what is known, and the next step                      updates
AppRelease         what GitHub says, and what of it is believed          updates
UpdateInstaller    one for each kind of system                           updates
```

**A new version is not a choice.** When the app starts, `UpdatePrompt` asks GitHub whether there is one, in the
background. If there is, a dialog is in front of everything until it is installed, and nothing closes it. One
press on its button gets the new version and installs it. Nothing is downloaded before that.

Some are let in without it, because they could never get past the dialog:

- without the internet, or if GitHub does not answer, nobody knows of a new version
- if a store has installed the app, it may not have the new version yet
- if the release has no package for the device, and in a build of one's own

The package for Google Play does not ask at all, because Google Play does not allow an app to replace itself.

So a release that does not start locks everybody out until there is a better one. Without the internet, the app
still opens.

What is downloaded comes over HTTPS from the releases of this repository. If the answer names a file anywhere
else, the whole answer is refused. The size and the SHA-256 have to be those in `SHA256SUMS`, and those that
GitHub has worked out, before anything is unpacked. The notes of a release are shown as text, and links in them
cannot be followed.

This protects from a damaged file, and from somebody between GitHub and the user. It does **not** protect from
somebody who can publish releases in the repository, because the checksums come from the same place as the
files. On Android there is a second lock: the system refuses a package that is not signed with our key. Windows
and Linux have nothing like that, because our packages for them are not signed. Whoever wants to be sure can
check where a file was built with `gh attestation verify`. Because the app downloads the file and not a browser,
Windows does not mark it as coming from the internet, so SmartScreen does not ask about the new version.

| System | How |
| --- | --- |
| Windows, Linux | `FolderInstaller` replaces the files of the app, and starts it again |
| Android | `AndroidInstaller` hands the package for the same kinds of processors to the system, which asks the user |
| macOS | Only the page of the release. The app runs in a sandbox and cannot change itself, and what it writes is quarantined. We do not try to get round that |
| iOS | Only the page of the release |

Where a store or a package manager has installed the app, where it may not write in its folder, and in a build
of one's own, there is only the page too.

**On Windows and Linux** `tar` lists the archive before it unpacks it, and only plain files and folders with
simple names are accepted: no links, and no way out of the folder. Then `FileSwap` does the rest:

1. The new files wait in the folder `rooklab-update` in that of the app, so on the same disk. A list of them
   is written down.
2. The old files are moved in there, and the new ones to their places. Windows allows this with a program
   that runs, although it does not let anybody overwrite or delete it. Only the files in the list are touched.
   So files of the user stay, and also old files that the new version no longer has, which do no harm.
3. The old version starts the new one and waits. When the new one has loaded everything, it says so with the
   file `started`, and the old one ends. Then the new one deletes the old files.

If a file cannot be moved, or the new version ends or says nothing for a minute, everything is moved back,
and the user can go on with the old version. If the computer is turned off during step 2, the next start sees
the list and moves everything back. That needs a program that can start: in the fraction of a second in which
the files change places, a power cut can leave a mix that does not. Then the package has to be unpacked again
by hand. Games and settings are at another place, and nothing here touches them.

A script that does this after the app has ended would be simpler, but it would need the paths of the user in
the language of a shell, and nobody would notice if it failed. Every window of the app holds a lock, so an
update does not begin while a second one is open.

One version begins an update and the next one finishes it. So the names in `FileSwap`, those of the packages,
and the folder `RookLab` in them must stay the same.

## Analysing a game

```
GameAnalyser    a queue of games, one position at a time               library
GameAnalysis    a score and a line for each position. This is kept     library
GameReport      everything else, worked out when it is needed          library
```

`GameAnalyser` asks the engine about every position of the main line, from the last to the first: what the
engine has seen of the later positions helps it with the earlier ones. This happens in the background, so
the user can go on with something else. If the settings of the engine change, it goes on with the new one.

A report is *quick* or *deep*, each with a limit that the user can change. The analysis remembers both. A quick
report can be replaced by a deep one, and stays until that is finished.

Only what the engine said is kept. The accuracy and the classes of moves are worked out from that, so
they can get better without analysing the games again. Scores become *winning chances*, because losing a
pawn matters in an equal position and hardly in a decided one:

| Winning chances given away | |
| --- | --- |
| 5 percentage points | inaccuracy |
| 10 | mistake |
| 15 | blunder |

These limits, the formula for the chances, and [the one for the accuracy](https://lichess.org/page/accuracy)
are those of Lichess, so the numbers mean what people are used to. What
the engine would have played is never wrong, even if the score gets worse one move later.

When practising, any move counts as good that would not get a sign in the report. The engine looks at
it with the same limit as at the game, for 5 seconds at most. Time and nodes lead to another depth in every
position, so what looks worse than the best move is compared again, with the best move seen as briefly.

## What the games say

```
Punishment, MoveIdeas   what the best answer to a move does, from the rules of chess   insights
GameFacts               what counts about one game. This is kept                       insights
Insights                what many games have in common, worked out when it is needed   insights
GameGroup               whose games: the user's, those of a player or of a person
                        with several accounts, or the others                          library
```

Reading a game takes a few milliseconds, which is too long for a thousand of them each time. So `GameFacts`
are kept next to the analysis, as JSON. They are thrown away when the analysis or the side of the user
changes, and when `GameFacts.version` goes up. `InsightGames` finds those that are missing in the
background, forty at a time.

Everything about insights belongs to a `GameGroup`. What is kept in the database is only about the side of the
user. The facts about other players are worked out again each time the app is started. `features/games` may not
know `features/insights`, so `app` hands what the games say to the page of a player, as one of its tabs. `MainFinding`
is the first thing there, and can stand on any other page as well.

Whoever adds a player says whether that is them. Pages that need the user's own games and have none show `WhoAreYou`: it
offers the players and the names in files that the user could be, and then to analyse some of their games. Each piece of
advice (`Finding`) has a button to the exercise that helps most with it.

Everything that can be counted is a `Topic`: a habit, a strength, a cause, an idea. `Insights.occurrences`
says for each at which moves of which games it was. A number on the page is the length of such a list, so it
can never disagree with the games that it leads to.

The rules only look at the move that the engine would answer with, and at who attacks what. Where they
cannot tell why a move was bad, they say that the position got worse, and do not guess. A habit is only
named when there are enough cases of it. The limits are in `insights.dart`.

The report uses the same rules to answer "why?". `ExplanationWords` puts the answers into sentences, and `MoveAnswers`
shows them. The game against the computer uses the sentences as well, and whoever has just tried a mistake again reads
the same answers there. So both are in `exercises`.

## What somebody plays

```
positionKey     a number for a position: the same however it was reached        chess
PositionStore   the file `positions.db`, which can be made again                storage
PositionIndex   keeps it in step with the library, in the background            library
OpeningLoader   more games of a player than anybody wants in the library        library
PlayedGame      a game in the index, from the side of whom it is about          library
FindGames       shows the games in which a position occurred                    library
```

The index has a row for each position of each game: its number, the game, after how many half-moves, and the move that
was played. The number is made from the first four fields of the FEN, which is also how the opening book compares
positions.

- **It follows from the games,** so it is in no backup, and a missing, damaged or outdated file is simply made again.
  `PositionIndex` compares the identifiers in it with those in the library, at the start and whenever the library
  changes, and reads what is missing 200 games at a time in another isolate. It stops wherever the app is closed, and
  goes on there.
- **Games that are only loaded for the openings** are in the index with their PGN, but not in the library, and of their
  positions only the first 40 half-moves are. Opening one puts it into the library. If the index has to be made again
  they are gone, and can be loaded again. `pages` says where to go on loading.
- **Who a game is about** is worked out when it is asked, because the user can say so at any time. The filters are
  applied in Dart as well: the start is in every game, and even there that takes less time than a frame or two.
- **Ratings** come from the same games. Lichess also tells the whole history, and Chess.com only the latest and the
  highest, so there the chart begins with the oldest game that is loaded.
- **A person with several accounts** is a row in `people` for each of them. Joining and separating change no game. The
  accounts of the user are not in it, because `UserGames` has the games of them all.

## Playing

`PlayController` holds the game and decides who does what. `GameSetup` has a player for each side: a `Person` at
this device, or an `Opponent`. That makes three kinds of game, which `Pairing` names. If only one of the two is a
person, it is the user, and `side` says which side that is.

Four kinds of opponent answer the same question, which move to play:

- **Maia** gives every legal move a chance: how often people with that rating would play it. `pickMove` draws
  one by those chances, and leaves out the least likely, so that the same position does not always
  get the same move, but also never an absurd one. It runs in an isolate, away from the screen.
- **Characters** such as Spark begin with the chances of Maia as well. Each has a taste, in `tastes.dart`: points
  for what a move does, such as giving check, exchanging queens or taking squares from the other pieces. The
  points become a factor for the chance of the move, and then `pickMove` draws one as usual. So a character plays
  what people play, but some of it far more often. It also has openings that it knows by heart. Mirage goes one
  step further: it asks Maia what people would answer to its likeliest moves, and prefers those after which many
  of them go wrong.
- **Programs of the past** look a fixed number of moves ahead. That search is what they share, in `LookAhead`.
  Which moves they look at, and how they judge a position, is what makes them different.
- **Stockfish** gets a *skill*, with which it now and then prefers a weaker move, and a depth and a time. So
  its choice is not always its best line, and `Engine.choose` returns what it says at the end.

There is one engine, and it also comments and gives hints, always with its full skill. These tasks run one
after the other: while the user thinks, the engine looks at the position. When the user has moved, it judges the
move, and only then may the opponent think. If the engine fails, a game with Maia goes on without comments.

What the engine has found about each position stays in the state, in `Coach`. So the moves of both sides can be
judged without a second search, with the same words as in a report. After a blunder or a missed win the `Coach`
says that the game is paused. Then the clock stands still, and the opponent only thinks after `playOn`. What
the user wants to know is in `Help`, one switch each. The pause is on by default, so it alone never asks anybody
to download Stockfish: without it, the game goes on without a pause.

A game "without help" is one whose `GameSetup` says so, and that is saved with the game. `Help.within` leaves
nothing of the help then, whatever the switches say, also after a restart.

Anything that is being thought about when the game changes, by taking back a move, by leaving the screen or
when the coach pauses it, belongs to an old `_turn`, and its answer is ignored. A pre-move is dropped then, too. If
it is still there and still legal when the opponent has moved, it is played after a short wait, in which no clock runs.

`BotManners` decides when an opponent resigns, offers a draw, or takes one. It goes by what the `Coach` knows about
the positions in which the user had to move. If nobody else wants to know that, Stockfish is asked only when it
matters, while the user thinks, and like the pause this is no reason to download it: without it, opponents do none
of this. One that was lost from the beginning, in a position that the user had set up, does not resign, because they
want to practise how to win that. In a game without help it is all the same, but then nobody says why an opponent
declines a draw, because that tells how the game stands.

The records against the opponents are not numbers that go up, but a row for each finished game, with the
identifier that it has in the library. So the same game cannot count twice when a backup is restored, and deleting it
from the library does not change the record.

The clock keeps what was left after every move, and measures the current one with a stopwatch. So taking back a
move, or playing on from an earlier position, is only cutting off the end of two lists. It runs while the user can
see the game, and not before White's first move. When it runs out and the other side could not give mate with what it
has, it is a draw.

Two people, or two bots, have no `side`. So `Help.within` leaves nothing of the help there either, and for two
people the engine is not even started. The texts say White and Black instead of "you", and the library keeps the
game as one of others. They have no `opponent` either, and what is about one asks for that: pre-moves, resigning,
offers of a draw, records, and playing on from an earlier position. When two people play, `Turning` says what turns
to the side to move: nothing, the board, or the pieces with the name and the clock above them.

Two bots go on by themselves, at a `MatchSpeed`, until somebody pauses them or looks at an earlier position. `Pace`
says whether the game runs, stands still, or makes one move and then stands still. That has nothing to do with the
pause of the `Coach`, which waits for the user. Bots do not claim draws, so the first that could be claimed ends the
game, and so do 150 moves. Whoever watches can have an evaluation bar, with a switch of its own. Then the engine
looks at every position before the next bot thinks, and at the last one while the match is paused. Nobody waits for
their own turn there, so a bot, or the engine, that does not answer for a minute counts as one that has stopped
working.

## The page of a player

`PlayerScreen` is the page about any `GameGroup`: the user, a player, a person with several accounts, or the other games.
It has a tab for the games, for what they say, for the openings, and for the ratings if a site knows some.

- **Each tab has an address** (`PlayerTab.pathFor`). They are next to each other in the router, with the same key for
  their pages, so it is one page that stays as it is, and going back leaves the player. An address that an earlier
  version had, with `about` in it, leads to where its page is now.
- **One filter** (`insightFilterProvider`) is for all of them, for as long as the app is open. The openings leave out the
  side and the result, because that page is about both.
- **The page of the user** is below the page about [their own games](#the-page-about-the-users-own-games) and below the
  list of games. It starts with what the games say, and asks no site by itself.

## The page about the user's own games

On the first page, the user's own games are one row, like the puzzles. Everything about them is on `OwnGamesScreen`,
at `/training/games`, and what it leads to is below that address, so that going back leads there: `mistakes`, `own`
for the puzzles, `insights` with all tabs of the user's page, `finding/:topic` for what it says to work on first, and
`game/:id` for the last game. Earlier versions had the first three right below `/training`, and those addresses still
work.

- **At first** it asks for a name on Lichess or Chess.com, right on the page (`OwnName`). Nobody is asked whether that
  is them. The user is only marked when the site has answered (`PendingClaims`), so a wrong name leaves nothing
  behind.
- **Later** it has the mistakes, the last game, the first finding, and the way to the rest. The games feature does not
  know the training or the insights, so `app` hands it their cards. Without an account, but with games from files or
  against the computer, it is the same page with a row that asks for the name.
- **It looks for new games** when it opens (`lookQuietlyProvider`), only for the accounts of the user, and not again
  within ten minutes while the app is open, whatever the answer was. Everything has its place before the answer comes, and a problem is said
  in the line with the name, so nothing moves. The pages below it do not ask, even if somebody opens them by their
  address.
- **`_Layout`** says how the parts stand, by the width in letters and the height. The cards have no `LayoutBuilder`,
  because those that stand beside each other are as high as the highest of them (`PictureCard`).

## Games from Lichess and Chess.com

```
PlayerGamesController   what has been loaded, and what went wrong          features/games
loadGames               one page of games, the same for both sites         online
Web                     one request at a time, waiting when told to        online
```

- **Nothing is loaded unless the user asks.** `Web` is the only code that connects to anything, and a test goes
  through the app and checks that it was not used. Only two things happen by themselves: the app
  [looks for a new version](#updates), and sends [statistics](#statistics). Opening a player asks for their games, and so
  does opening the page about the [user's own games](#the-page-about-the-users-own-games), but not at every visit.
  In a wide window, the page of the first player is there without that (`PlayerScreen.isChosen`). So it shows what is
  on the device, and has a button to get the rest.
- **A page** is fifty games on Lichess and a month on Chess.com. The list of a player is kept until the app
  closes. Only games that the user chooses go into the library. The page of a player puts them together with
  the games of this player in the library, by date, and shows each only once (`playerEntriesProvider`).
- **The link of a game** says whether it is in the library already. It is read from the PGN by `linkOf`, because
  the lists of both sites write it in another way.
- **The picture of a player** is asked for after the first page of games, and kept in the database. Lichess has
  none, only a small figure that players choose, the flair. If it cannot be had, nothing is said.
- What the sites send is not trusted: an answer in another form is an error that the user sees, and an address
  in an answer is only followed to the same site.

## Feedback

```
_FeedbackDialog       what the user sees                                  features/settings
FeedbackController    what is written, and how sending it goes            features/settings
Web.sendForm          one attempt to deliver it                           online
site/feedback.html    the same form, for whoever cannot start the app     site
```

The app posts the message to the website as a browser would. Netlify, which hosts the site, keeps it and passes it
on by email. When it publishes the site, it looks for forms in the pages, and it only takes the fields that it has
found there. So the app and the page must have the same ones, which `test/site_test.dart` checks.

- **Nothing is reported as sent unless the site has taken it.** An answer of 2xx, 302 or 303 counts, and anything
  else does not: a form that Netlify does not know gets a 404. Otherwise the user would wait for an answer to a
  message that nobody got. Whether the email arrives after that, the app cannot know.
- There is only one attempt, because a second one could deliver the message twice. The user can try again.
- **The draft** is in a provider, so it survives the dialog, but it is never saved. It is gone once it is sent.
- Only the message, the address if there is one, the version of the app and the name of the system are sent. One
  more field is always empty: programs that fill in every form write something there, and Netlify drops those.

## Statistics

```
UsageWatcher        counts visits and pages, and notes how the app is              app
UsageObserver       counts and notes for parts that know nothing of this          app
ErrorLog            hears of every error, and leaves out what is the user's       app
readPastRun         how the app has crashed before this start of it               app
Statistics          whether something is counted, and the number of the device    statistics
Trail               the log: what the app and the user did last                   statistics
LogLine             what the app can write into it by itself                      statistics
Outbox              what waits to be sent, and when to try again                  statistics
PostHog             writes events and the log in the way that PostHog wants       statistics
Web.sendJson        one attempt to deliver it                                     online
```

[STATISTICS.md](STATISTICS.md) has everything that is counted, what it is for, and which rules hold. This is how the
code keeps them:

- **An `Event` cannot say anything else.** There is a constructor for each thing that can be counted. It takes numbers,
  which become ranges, and names from the code, but never a text. A test compares all of them with STATISTICS.md and
  the privacy policy.
- **Whoever counts need not ask.** The function in `countProvider` can be called at any time, and never fails. It does
  nothing if the user has switched the statistics off, or if the build has no key. Then `statisticsProvider` is null.
- **`UsageObserver` listens to Riverpod.** It sees how downloads, updates and the analysis of games end, and which
  providers fail. So those parts need not know that anybody counts. An engine of the user's own has providers that it
  does not listen to, because nobody else has to know that there is one, or that it does not work.
- **The number of the device and what waits** are together in `statistics.json`, so that all of it goes when the user
  switches it off. Whatever is still on its way then has no effect any more. That it is off is a setting like the
  others, so it goes along to another device, and the number does not.
- **What could not be sent is sent again,** whether there was no connection or PostHog could not take it. `Outbox` waits
  longer after each attempt, and drops what is too old or too much. PostHog may have taken an event all the same, but it
  notices that by the number that each event has.
- **Every error gets to `ErrorLog`,** because it listens to `FlutterError.onError`, to what nobody has caught, and to the
  providers that fail. Whoever catches an error and can go on without reports it with `FlutterError.reportError` or
  `reportStorageError`, and nothing more. What is meant to happen, such as no connection, is not among them: see
  `ErrorLog.isExpected`. An `ErrorReport` has the class of the error, words from the code, and places in the code. **The
  text of the error is never in it,** because it can have a name, a file or a game in it.
- **A crash ends the app before it can say anything.** So `Crashes.kt` and `windows/runner/crash_note.cpp` note where the
  app was, Android keeps a list of its own, and `readPastRun` reads all of it at the next start. The release for Android
  keeps the names of its classes (`proguard-rules.pro`), or the places in Kotlin would say nothing. `Trail` is saved with
  the statistics, so the log and the version are those of then.
- **The log stays on the device until something goes wrong.** `noteProvider` takes a `LogLine` at any time, and like an
  `Event` that has a constructor for everything that it can say, and no text. An error, a crash or a line that is trouble
  by itself sends what was not sent yet. The log has an `Outbox` of its own, so if PostHog does not want any more of it,
  the events go on. `Web` tells `onAnswerProvider` what each site has answered, and `interruptions` counts lost
  connections, so neither knows of the statistics.
- **No event is needed to understand another,** because any of them can be missing. So `app:visit_start` says every time
  for about how long the user has had the app, and there is no event for the first start.

## Training

Two kinds of exercise look the same to the user, but are judged in different ways:

- An **`Exercise`** has one right line: puzzles, openings and traps. It is a value that knows whose turn it
  is, and what was wrong. `ExerciseView` shows it, and plays the moves of the other side.
- A **mistake** from a game can have more than one good answer. `PracticeView` asks the engine, through
  `MoveJudge`, about any move that is not the best.

What comes back is a *review*, with a level that goes up when it went well and back to nothing when it
did not. The level decides after how many days it returns. Days begin at midnight, not 24 hours after the
last time, so that everything for a day is there in the morning.

A mistake is stored as no more than its game and the number of the move. Everything else follows from the
analysis. So when the user changes which side they played, or analyses the game again, only the list has to
be brought up to date. That happens when `trainingProvider` next reads it: `mistakes_taken` says for which
games it still has to.

The puzzles and the opening book are text files, read into memory in a few milliseconds when they are first
needed. Positions in the book are found by the first four fields of their FEN, so it does not matter by which
moves they were reached. `test/training/training_data_test.dart` plays through every puzzle, every named
opening and every move in the book.

**Everything that is due** is one list, `dueProvider`, whatever kind it is. The first page, "Today", says how much
that is, and `TodayScreen` goes through it. The list is made once at the start, so what comes back later that day does not
join it. A position that is in two repertoires is there once. A page can also be about a part of the list (`DuePart`):
the first page has everything but the mistakes, which are on the page about the user's own games.

**What can follow** is in `waitingProvider`: the new puzzles that belong to today in one set (`SpacedSet.newOn`), and
one open cycle of Woodpecker. There is never more than one of each, so nobody has to choose from a list. The end of
`TodayScreen` offers them. With nothing due, "Start" begins with them.

A **hint** names the piece that has to move, and the next press shows the move. A puzzle with a hint does not count for
the rating, and an exercise with one comes back sooner. In a set, a puzzle with a hint is missed. The button says so
before, and the text says so after it. There are none in Puzzle Streak and Puzzle Storm.

**`ExerciseLayout`** is the page of every exercise. With the board above, the button is at the bottom. With the board
beside it, the button follows the question, and `ExerciseProgress` says at the end of the panel how far the user is. What
comes once more is counted apart, so that the end stays where it was. The button is always in the same place, whatever
it says and however much there is to read. So it ignores taps for a moment after it has changed (`DoubleTapGuard`), and
nobody skips an exercise by tapping twice.

**A repertoire** is a game with variations for one side, stored as PGN. Its answers are looked up by position, so one
that is reached in two ways needs an answer only once. `Coverage` follows it through the opening book, level by level:
the moves of the other side split the games as they do in the book, and the user's own do not. What is left without an
answer is a gap, unless it is rarer than the limit that the user has chosen. In a backup, the later version of a
repertoire wins, because two versions of the moves cannot be joined without asking. What the user knows is a review for
each side and position, not for each repertoire. So it stays when moves are added, taken out or brought back.

**Puzzle Streak and Puzzle Storm** follow the rules of Lichess, from the source of its app. `StreakRun` and
`StormRun` are values without timers. A run of Storm knows *when* its time is up, not how much is left, so the
clock is right after the app was hidden, and a move that comes too late does not count. `PuzzleLadder` makes
the puzzles harder step by step, and reads the next ones from the `PuzzleSource` before they are needed. Every
run is in the database from its first puzzle on, so closing the app loses no score. A streak also keeps what it
takes to go on with it.

**Woodpecker** is one set of puzzles, solved again and again.

- A `WoodpeckerSet` keeps a copy of its puzzles. So it stays the same when a download is deleted or replaced, and on
  another device.
- A `Cycle` begins with its first attempt, and ends when each puzzle has one, or when the user ends it. So nothing has
  to be written when a page opens or closes, and an empty cycle cannot be there. Which cycle comes next, and on which
  day, follows from the attempts and the plan (`SetStage`).
- An attempt is written once, at the moment when the puzzle is solved or missed, and never changed. What is on the
  screen does not follow from that. The page has read what is left of the cycle when it was opened, and goes through
  it.
- The time runs while the user can see the puzzle and it is their turn. `InFront` and the state of the app say when it
  has to stand.
- `SetHistory` has all that the page of a set shows about single puzzles. A set of 1,000 puzzles has 7,000 attempts
  after seven cycles, so this is read only for the set that is open. The list of sets adds them up in the database.

**Spaced repetition** is a set of puzzles of which each comes back on its own.

- The database has a log for each set: every answer, with its time, and when the user left a puzzle out, took it in or
  began it again. Nothing that follows from that is stored. `SpacedPuzzle` goes through the log of a puzzle and has the
  rest: how well it is known, when it is due, how often it was forgotten. So a change of the plan counts at once for all
  puzzles, and two devices put their logs together without a conflict.
- `Memory` has the rules, as two numbers and how they change with an answer. It knows neither a date nor the database.
  What was a mistake, or quick, or slow, is decided once (`answerOf`) and stored as such, so a later change of the plan
  does not rewrite what has happened.
- A puzzle is due on a day, not at a time, as everywhere in the training. `_varied` moves it by up to five per cent.
  That looks like chance, but follows from its name, because a date that changed whenever somebody looks would be no
  date.
- `SpacedSet.trainingOn` makes a training with an end. The page goes through that list and does not follow the state,
  for the same reason as in Woodpecker. What was missed comes once more, but only the first answer is in the log.
- What is due is also a `Due`, so "Start" on the first page has it. New puzzles are not, because nobody has to begin
  them today. They are offered once everything that is due is done.
- `SpacedSet.newOn` says how many new puzzles belong to a day: as many as fit into one training, with what is due and
  what was done already. More can be `ready`, for whoever asks for them.
- People choose how much there is to do on a day. `withDaily` finds out how many puzzles they learn at the same time
  then, which is what the plan has.

**All sets are on one page**, `/training/sets`, and a new one is made on `/training/sets/new`. The addresses of single
sets still begin with their method, `/training/woodpecker` or `/training/spaced`. Those two show the same page of all
sets, with the same key, so that going back from a set looks like going back.

**Choosing puzzles by several themes** is in `puzzle_file.dart`. A file has a list of places for each theme, and a
puzzle about two of them is in two lists. It counts only in the first one that was asked for. So none comes twice, and
each is as likely as the others, without putting together lists that can have a million places.

## Puzzles from the user's own games

A puzzle is a chance that a player missed: the position before the move, with the player to find what was
better. The other side's chances are not used, because the point is to do better the next time.

- **`missedChances`** finds the moves that may do, in the analysis that is there already. That is fast, and
  leaves a few for each game.
- **`PuzzleMaker`** asks the engine about those again, with three lines and a little deeper. There has to be one
  clear answer at each move. The line ends before the first move where there is none, and a mate has to be
  played to the end. It knows nothing of the app: it gets a function that asks the engine.
- **`PuzzleFinder`** does that for one game after the other, in the background. It lets an analysis go first,
  and stores what it has found after each game, together with the fact that the game was searched. Games that
  are analysed while the app runs are searched by themselves. Earlier ones are searched when the user wants it,
  because that can take hours. It never asks for the engine by itself.
- **`OwnPuzzles`** has them all. A new puzzle can be trained at once (`ready`). The user can leave out one that they do
  not like (`blocked`), and bring it back. `published` is from the time when each had to be approved, and is the same as
  `ready` now.

The name of a puzzle consists of the player, the position and the first move. So the same puzzle from two games,
two analyses or two devices is one, and keeps its decisions and results. When a game is analysed again, only
puzzles without either can disappear. When a game is deleted, its puzzles are hidden at once and deleted at the
next start, because the user can take the deletion back.

## Studies

A study is one game: a position or a whole game, with its variations, comments, arrows and marked squares. `Studies` keeps
it as PGN, and reads that only when somebody opens it, because there can be thousands. A study without a folder is in the
inbox. Folders are in folders, and `Folders` deletes one together with everything in it, which can be undone.

**On the board** a study is open and not a copy of it. `BoardController` writes every change into the study whose identifier
is in `BoardState.study`, with nothing to save. Undo knows to which study an earlier game belonged, so going back never
writes one study into another.

**Cards** are what a study asks when it is trained, and `CardKind` says which:

| Kind | One card for | Asks |
| --- | --- | --- |
| `opening` | each position in which the user is to move | the move. A repertoire does the same |
| `lines` | each line from the first position to its end | the moves of the user along it |
| `oneLine` | the whole study | the same, along a line that is chosen by chance each time |
| `goal` | the whole study | to play against Stockfish until a goal is reached, such as a mate in ten or a position that is still equal |

`studyCardsProvider` works out the cards from the game and keeps only how they went, under a name that comes from the
position. So a card keeps its progress when something else in the study changes, and disappears with its move. They come
back after the same intervals as spaced repetition, and Today counts them.

In `GoalExercise`, nobody has to find the only move. A goal is missed when the winning chances fall below a limit, which is
lower than the one for having reached it. So a small mistake can be made up for.

**Solutions** come from `Solver`. It looks at all first moves before any second one, so that the variations are about as
long as each other if it has to stop: after 250 positions, or when the user has seen enough. It always ends with a move of
the side that has to find them.

**Openings** in a study are compared with the book and with the games of the user like a repertoire, by the same code:
`studyCoverageProvider` says which answers are missing, and `openingStudiesProvider` lets the report on a game and the page
of a study say where a game has left it.

## Boards in pictures

`openPictureProvider` shows the page that scans a picture, from anywhere in the app. A picture comes there in these ways:

| From | Where | How |
| --- | --- | --- |
| The camera | phones | `takePhotoProvider`, with the camera app of the system |
| A file or the photos | everywhere | `choosePictureProvider`, with the dialog of the system |
| The clipboard | everywhere | `PictureChannel.paste` |
| The screen | Windows | `PictureChannel.captureScreens` |
| Another app | phones and macOS | `PictureChannel.listen` and `take` |
| A file that is dropped on the window | computers | the same |

`PictureReceiver` is around the whole app. It hears when another app or the user gives us a picture, and asks the channel for
it once at the start, because the app may have been opened with one.

1. `Picture.read` makes plain pixels of the file, and `findBoardsProvider` finds the boards.
2. With several boards, the user chooses one, or keeps several of them as studies at once. Without any, they draw a box
   around one. `flatten` makes a picture of its own of what is in that box, as if seen from above, and the eyes look at that
   once more.
3. `CheckBoard` shows the board beside its place in the picture. `toCorners` takes the picture of a board at any angle to a
   square, so that both can be compared square by square. Squares that the eyes are not sure of have a ring in both.
4. Only a position that can occur in chess can be used.

A `ScannedBoard` is one board of a picture with its `BoardDraft`, which is what the user has made of it so far. So what was
corrected stays that way while they look at the other boards, and when several are kept at once. Whatever goes wrong while
RookLab looks, and eyes that do not answer within a minute, end in a message, and the boards that were there before stay.

`correctBoardProvider` shows the last two steps to somebody who has found a board elsewhere, such as in a book.

Nothing of a picture is kept. Where a system makes a copy for us, that is deleted as soon as it is read.

`showShareDialog` does the opposite: it gives a position away as a picture, as FEN, or to Lichess or Chess.com. `PositionPicture`
draws the same on the screen and in the file, with the largest pieces that we have and not those of the screen.

## Sheets with exercises

`openSheetProvider` shows the page on which a sheet is made, from anywhere in the app. It gets the exercises as games:
the first position is the exercise, and the moves are its solution.

1. `layOutSheet` works out what is where, and returns pages. A `SheetPage` is a list of what is on it: texts, lines, boxes
   and pieces, each with its place in points from the top left corner.
2. `SheetPainter` draws these on the screen, and `writeSheet` writes them into a PDF. Because both only follow the list,
   the preview is always what comes out of the printer.

To break the lines, the layout has to know how wide each word is. `SheetFonts` reads that from our own fonts, which also
become part of the PDF. They have the Latin letters of most European languages. A word with other signs, such as a name in
Russian or Chinese, is drawn by the system into a picture, and the layout is done once more with its width.

The pieces are shapes and not pictures, so they are sharp on every printer. White ones are white with a black outline,
and the dark squares are light grey, to save ink and to leave room for notes.

## Boards in pictures

`findBoardsProvider` gets a picture and gives back the boards in it. `Eyes` looks for them in an isolate that stays alive,
one picture after the other, with three small networks:

1. **Find** sees the whole picture, at most 384 pixels wide and high. For each place of 8 x 8 pixels it says whether the
   middle of a board is there, and about where its corners are. So it finds many boards at once, also turned ones.
2. **Straighten** sees one of these boards, drawn as if from straight above, and says how far each corner is off. That is
   done two to four times, until the corners stay where they are, mostly within a few hundredths of a square. A board that
   stands on its corner looks to the first network like a smaller one that does not. So if nothing comes of a place, `Eyes`
   tries it once more, turned by an eighth.
3. **Read** sees the board as if from straight above, with 32 pixels for each square and a margin for the coordinates. Its
   squares look at each other before it says what is on them: whether a shape is a bishop or a pawn is easier to tell next
   to the other pieces. It also says which squares are marked, who is at the bottom, whether the picture is on its side,
   and whether this is a board at all.

`lib/scanner/understand.dart` makes pieces of these scores:

- **Squares that look alike decide together.** In one picture, all white knights are mostly the same drawing. So the scores
  of a square become a mean with those of the squares that look most like it, on all boards of the picture.
- **Sense for chess.** A side has one king and at most eight pawns, and pawns are never on the first and the last rank. What
  is rare but legal, such as a second queen or no king, costs so little that it only matters when the network is not sure.
- `certainty` is how likely the piece is, as the mean of the chance with and without the sense for chess. So a square on
  which only the rules decide is not sure.

If a square of a board has a certainty under 0.8, `Eyes` looks at the board from two more places, a bit larger and a bit
smaller, and takes all three together. Whose turn it is follows from two marked squares, if that fits.

`lib/scanner/network.dart` runs the networks, with four numbers at a time. `tool/scanner/eyes.py` does the same as
`Eyes`, to measure it with thousands of pictures. Both must draw a board from above in exactly the same way, or the
numbers mean nothing.

The networks learn from pictures that `tool/scanner` draws, and nobody has to collect any: websites, pages of books,
photos of both, and things that only look like a board. Some sets of pieces, boards, fonts and prints are kept out of
that, to measure with. `eyesVersion` goes up with each new file, and with new rules that read the same
picture differently, so that the reader looks at its books again.
[The plan of the scanner](docs/scanner-plan.md) has the numbers.

## The rules of chess

dartchess decides everything that follows from a single position: legal moves, check, mate, stalemate
and insufficient material. Repetition and the 50 and 75-move rules depend on the game as a whole, which
dartchess leaves to its users, so those are in `lib/chess/game_status.dart`.

Two positions count as the same when the pieces, the side to move, the castling rights and the
*possible* en passant captures are equal (article 9.2.3 of the FIDE Laws of Chess). We compare
those directly. Hashes could collide.

## State

Riverpod providers hold state that has to outlive a widget. Each is a `Notifier` with an immutable
state. Anything that only matters to one widget stays in that widget.

`preferencesProvider`, `savedBoardProvider` and `savedPlayProvider` have no value of their own. `loadApp` opens the files and
passes them in, because the first frame needs them. Tests start the app with the same function, and with
files in memory.

Every board in the app looks the way the user chose: `BoardView` follows the settings in
`board_appearance.dart` by itself.

## Notes and drawings

They are kept where PGN keeps them: in the comments of a position, together with what programs write there.
`Annotations` takes a comment apart and puts it together again, so that a changed note does not lose the time
on the clock. A drawing is a change of the game like a move, and can be undone. chessground can draw too, but
keeps what is drawn to itself and forgets it at the next move, so `DrawingLayer` listens above the board.

A click on the board that neither chooses a piece nor moves one removes the drawings of the position, as on
Lichess. `BoardView` finds out by comparing what is chosen before and after the click (`onIdleTap`). Notes stay.

## Threats and key elements

Marks point out what is easy to miss. `marksIn` gets a position and says what there is on which square, for
both sides, by the rules of chess alone. The `Mark`s become signs, arrows and lines (`BoardMarks`), which the
board draws and adds to its words for screen readers. A page asks for them with `marksOn`, which also knows
whether the user wants them there. They are worked out once for each position. All of them together take about
a third of a millisecond on a desktop PC.

Only the boards on which marks give nothing away ask: the analysis board, a report, a game against the
computer, and repeating mistakes. A test visits every page and looks for others. Whoever plays is not shown
what they threaten themselves. A game without help has no marks until it is over, and while the coach points at
something, nothing else does. A planned move gets its squares for itself.

`gainOn` in `marks/exchange.dart` plays the captures on a square one by one, because a mark has to be right:
a piece that is pinned can still take what pins it, and taking can end a pin.

One mark needs the engine: the best move for the side that is *not* to move. `threatProvider` turns the
position around and asks, for a short time. An engine does one thing at a time. On the analysis board the engine
of the board is asked, so that the threat agrees with the lines, and the analysis waits until it is known.
Everywhere else Stockfish is asked without tablebases, and the threat waits for everything else. The limit of
nodes, saving power and resting in a hidden window hold for it everywhere. In check there is no such position,
and no threat.

## Commands

Everything that can be done on the Board screen is a `BoardCommand`, which knows its name, its icon, its
keys, and whether it would change anything. The buttons, the menu, the keyboard and the overview of the
keys are all made from these, so they always agree.

Other pages say in `PageKeys` which keys they have. That is what handles them, and what F1 and `?` list, so there too
the two always agree.

On a desktop the field for typing moves has the focus. While there is text in it, keys that are used for
editing work on the text, and otherwise on the board.

## Storage

Everything stays on the device, except for the [statistics](#statistics). Only the backups that Android and iOS make,
if the user has them on, include it too.

- **Books** are in the database too, game by game, with the place at which each was left.
- **Settings** are in the platform's preferences, under the names in `PreferenceKey`. An unknown or
  damaged value counts as not set. A settings file that cannot be read is set aside rather than keeping
  the app from starting. What is only about this device, such as a folder or a program, is marked with
  `isOnlyHere`. No backup contains it or changes it, so a file from elsewhere never makes the app start a program.
- **The game on the board** is in `board.json`: as PGN, with the move at which it is open. It is written
  at every change, but only a few times a second, and when the app is left. That moment alone would not
  do: on Windows an app is not always told that its window closes. The file is replaced as a whole, so it
  is never half written. What could be undone is not kept.
- **The game that is being played** is in `play.json` in the same way, with its players and its clock. Once it is
  over, or the user leaves it for another, it is also in the library. Until version 1.9.0 every game was against the
  computer, and `readPlay` still understands how that was written.
- **Which position was in which game** is in `positions.db`. See [What somebody plays](#what-somebody-plays).
- **The number for the statistics** is in `statistics.json`. It is only about this device, so it is not part of a backup
  of RookLab or Android.
- **Games, reviews, training results, runs of Streak and Storm, the sets of Woodpecker and of spaced repetition, and
  the results against bots** are in `rooklab.db`, an SQLite database. A game is its PGN, what the list shows of it, and
  the analysis.
  `database.dart` has the steps that bring an older file up to date. A damaged file is set aside. If it
  cannot be opened for another reason, the app starts without it and says so.

**A backup** is a copy of the database, made by SQLite itself, with the settings in a table of its own, and
compressed. `Backup` never trusts such a file: it checks that it is whole, holds no code and is not too new,
brings it up to date like any older database, and only then merges it, all or nothing. Where both sides have
the same record, the one that was changed last stays. This is also most of what synchronising would need.
`restoredProvider` tells everything that shows stored data to read it again.

Synchronising is not planned, but must not require a rewrite. So features reach the database only through
`library`, and records have identifiers that are unique across devices and the time they were last changed.

## Layout

Navigation depends on the width of the window (`WindowSize`): a bar at the bottom below 600, and a rail at the side from
600. Both have names, except on phones that are too low for them. Where the width limits the board, a page with a board
and a way back of its own gets along without the rail (`AppShell.hasBoardAndWayBack`). The bar makes place for
exercises, because their button belongs there. Most are known by their address (`AppShell.isForExercises`), so that nothing
moves while one is loading or when the last one is done. The others are part of another page, like the mistakes in a
report. `ExerciseLayout` tells the shell about those through the `ExerciseRoom`. Within a screen, widgets go by the room
they are given. `BoardLayout` tries the panel beside and below the board, and picks whichever leaves the larger
board. The engine's lines are next to the controls in both cases, so that nothing else moves when they appear. If there
is not room for everything, the board comes first, and the move list gives way before the buttons do.

`PageFrame` gives a page its bar and its width: text stays as narrow as it is easy to read, and lists and cards may use
more. `TwoColumns` and `InColumns` put things side by side only if each gets the width it needs, which grows with the
size of the text. Games and Settings show their list beside the page where there is room for both.

Changing the size of the window never loses anything: the navigation state moves along when the shell
changes shape.

"Today" is the first destination, at `/training`, because it has something for everybody from the first minute, without
games of their own, downloads or the internet, and because it says what is due today. Whoever has done nothing yet is
asked where to start instead (`FirstStart`). The board is not a destination
but a place to work that other pages open: `BoardMenu` on Today and Games, and "Open on the board" in reports
and exercises. It has a branch of its own in the router, so it stays as it was. The shell remembers which
destination it was opened from, keeps that one marked, and leads back to the very page.

Going back leads from the board to where it was opened, and from the other destinations to Today. From there
it leaves the app, which stays in the background.

On a phone the board reaches the edges of the screen, where a swipe means "back" on Android. `EdgePieces`
asks Android for the squares with a piece that can be dragged. It cannot ask for the whole board: an app
gets 200 dp of each edge. Lichess Mobile hides the system bars during a game to get more, but we want
people to be able to leave a board as easily as any other screen.

## Accessibility

`test/app/usability_test.dart` visits every screen at every size, in both themes, and checks contrast,
the size and labels of controls, and that nothing overflows with text at twice its size. Animations are
left out when the system asks to reduce motion (`Motion`).

A button has its name on it. A sign alone is allowed only for what everybody knows, such as going back or to the next
move, and the test has the list of those. That list may only get shorter.

Everything that can be tapped has to tell screen readers what it is, and a test holds every screen to that.
Flutter's buttons do so by themselves. Its menu items and `InkWell` do not, and `AsButton` is for them.

A game can be played and followed without a pointer, and without seeing it: moves can be typed, every
move is read out in words (`MoveWords`), and the board describes its position (`PositionWords`). Tests
check what the app tells a screen reader, and for 1.0 we read the main screens on Windows through the
interface that NVDA uses. Nobody has listened to them in TalkBack, VoiceOver or Narrator yet.

## Performance

`tool/measure.dart` measures how a release build does with 5,000 games of 40 moves by each side, each with an analysis. On
a desktop PC with Windows, for 1.0:

| What | Time |
| --- | --- |
| Reading them from a PGN file | 5.4 s, in pieces, so that the app stays usable |
| Adding them to the library | 0.4 s |
| Reading the list of games | 13 ms |
| Opening a report | 1 ms |
| Finding the mistakes to train | 6 s, once for each game |
| Finding out what the games say | 7 s, in the background |
| Making a backup | 0.3 s |

Almost all of the time goes into working out which move a text stands for. `readMove` compares only the
moves that lead to a square the text names, which made it three times faster.

Finding the mistakes to train blocks the app, at about 1 ms for each game that was analysed since the last
time. An analysis takes much longer than that, so there are rarely more than a few.

The index of positions was measured with 3,000 tournament games on the same PC, in a test, so without the
optimisations of a release build. Filling it took 10 s in another isolate, and the app never stopped for more
than 0.1 s. It takes about 2 KB for each game. Finding all games with the first position takes 5 ms, and the
filters and counting their moves another 5 ms. It was not measured on a phone.

The window appears about 1.7 s after the start on that PC. An empty Flutter app takes as long: our own part
is less than 0.1 s.

## Decisions

### Flutter

One code base for five platforms, and the platform of the chess libraries we want to use. Lichess
Mobile shows that it works for a demanding chess app.

### dartchess and chessground

The libraries behind Lichess Mobile: mature, maintained and fast. We wrote no move generation, and no
board. The price is the GPL, which we want anyway.

### A copy of chessground in the repository

The published package contains every Lichess piece set, and Flutter puts all of them in the app. Some have no
clear licence. `tool/vendor_chessground.dart` copies the package with only the six that we offer, and leaves
the code as it is. Two of those, Staunty and Monarchy, are for non-commercial use only. That is a compromise:
they can be taken out by removing them from the tool and from `PieceDesign`.
*Reconsider* if chessground publishes its artwork separately.

### Boards and pieces of ShareChess, as pictures

`tool/import_sharechess.py` writes `lib/chessboard/sharechess.dart` and the pictures in `assets/boards` and
`assets/pieces`. The original pieces are SVG. As WebP they are small, are drawn quickly, and look the same
everywhere. A board is a few layers of colours, gradients and pictures, so most boards need no picture at all.
The textures are for non-commercial use only, which is the same compromise as above. Pieces without a licence
that lets others change them and pass them on are left out by the tool.
*Reconsider* the compromise before anything is sold.

### The official Stockfish on desktops, multistockfish on phones

Phones do not let an app start programs, so there the engine has to be a library, and `multistockfish`
from the Lichess developers is the one that is maintained. It does not support desktops. We could compile
Stockfish for those, but the official program is tested by many more people, and chooses the fastest code
for the processor by itself. The price is a download of 80 MB. *Reconsider* if `multistockfish` supports
desktops.

### The engine is downloaded only where that is possible

Windows and Linux run a program that the app has downloaded. Android and iOS do not, and there the engine is a
library of 3 MB anyway. On a Mac, the app is in a sandbox: what it downloads is put under quarantine, and is
not signed for the sandbox, so Stockfish stays in the app. Maia is no program but a file with numbers, so it
is downloaded everywhere.

The files come from the release of Stockfish and from the source of RookLab 1.1.0, both on GitHub, so there is
no server to look after. *Reconsider* if the Mac app gets a paid signature, or leaves the sandbox.

### Maia-3, run by our own code

Maia-3 covers all ratings with one network, and is the closest to how people play. We use the version with 5
million parameters: 10 MB in half precision, and a move takes about a tenth of a second on a PC. The larger ones
are more accurate, but five and sixteen times the size.

A runtime such as ONNX would add tens of megabytes and native code for five platforms, to run one small
network. Its few kinds of layers are fewer than 400 lines of Dart. `test/maia` checks them against the numbers that the
authors' program gives. The code is under the AGPL-3.0, which the GPL-3.0 allows combining with. *Reconsider* if
we want a second or a much larger network.

### Networks of our own that read chessboards

A network of somebody else would need a runtime such as ONNX, with native code for each platform, and a licence that goes
with the GPL for itself and for the pictures it has learnt from. What is needed is small: a board is flat and has 64
squares. Ours have about 2.6 million numbers, are a file of less than 3 MB, and run in our own Dart code like Maia does,
on every system and without a connection. We did not compare them with others.

They learn only from pictures that are drawn, so all of the truth is known, and nobody's pictures are in the repository.
The price is that the drawings must be as varied as the world is. What they do not show, the networks do not know.
*Reconsider* if users send us pictures that it often gets wrong, and they cannot be drawn.

### Characters that bend Maia

A character could also be an engine with odd values, such as one that overrates its queen. But an engine that is
made weak errs in ways that no person does, and Maia already knows how people of every strength play. A taste on
top of that keeps their mistakes, takes no time, and says in a few lines what the character is like.

Most tastes cost strength, but some win it: Granite hangs fewer pieces than beginners do. What makes up for that is
the `boost`: a character chooses from the moves of people with a higher or a lower rating than its own. The numbers
come from about a thousand games against Maia, and have to be found again when a taste changes.
`tool/bot_match.dart` plays such games. Characters end at 2200, because Maia knows nobody above 2600 to choose from.

### Programs of the past, written anew

[Morlock](https://github.com/herohde/morlock) has Turochamp, Bernstein and Sargon in Go. To ship that would mean a
program or a library for each of five platforms, for opponents that take a few hundred lines of Dart and mostly a
few milliseconds. Ours give the same values as Morlock, after the correction of five slips that
`tool/classics_reference` describes, and `test/bots` compares them. How strong they are, in ratings of Maia, was
found with `tool/bot_match.dart` too.

### When opponents resign and offer draws

Stockfish judged 120 games that bots with ratings from 800 to 2200 had played to the end against each other. Of those
that would have resigned after three turns with nine pawns less, 12 of 80 still got a draw or won. With twelve pawns
less it was 7 of 70, three of them because of a stalemate on the last move. So it takes twelve pawns, and spares the
user about eight moves. A draw is offered from move 41 on, after eight turns within a third of a pawn. That would have
happened nine times, and eight of those games were drawn anyway. `tool/bot_manners.dart` counts all this.

### dart:io for the web

There are a few addresses to ask, one after the other. `HttpClient` does that without another package.
*Reconsider* if the app is to run in a browser.

### A form of the website for feedback

An email from the app itself would need a password in it, which anybody could read, and a server of our own would
need looking after. GitHub wants an account, and everybody can read what is written there. Netlify hosts the
website anyway, and takes forms without a script. The price is that it keeps the messages, which the privacy policy
says. *Reconsider* if the website moves away from Netlify, or if there is more spam than feedback.

### PostHog for the statistics, without its package

PostHog draws the charts that answer the questions in STATISTICS.md, and takes a million events a month for free. Its
package would add the name and the model of the device, the time zone and the network by itself. It brings a library of
its own for each kind of phone, and is experimental on Windows and Linux. What we need is one request, which is the same
everywhere, and of which we can say every word. That holds for errors too: its package sends their text, in which there
can be anything. The log goes to another address of PostHog in the form of OpenTelemetry, and its package would send it
all the time, and not only when something goes wrong. The price is that `Outbox` has to do what the package would: keep
what waits, and try again. *Reconsider* if we want more than counting, or if PostHog changes
[that request](https://posthog.com/docs/api/capture-v1) or [the one for the log](https://posthog.com/docs/logs).

### flutter_soloud for sounds

It plays short sounds without delay on all five platforms, several at once, and lets the audio device rest
when nothing is heard. `audioplayers` needs GStreamer on Linux, and `sound_effect`, which Lichess uses, is
only for phones. We build it without the formats we do not need.

### PDFium for PDFs, without a viewer

Nothing else that is free draws every PDF on all five systems: Chrome uses it too. `pdfium_flutter` brings PDFium 158.0.8125
as a finished library, which is downloaded while the app is built. It needs the systems that we need anyway, iOS 15 and
macOS 12.

- For Android, Linux and Windows it is from [pdfium-binaries](https://github.com/bblanchon/pdfium-binaries), and for iOS and
  macOS from [pdfium-xcframework](https://github.com/espresso3389/pdfium-xcframework), both on GitHub.
- The SHA-256 of each file is in the package, which `pubspec.lock` holds to a checksum of its own. The build stops if a file
  has another one: in `hook/build.dart` of `pdfium_dart`, and on iOS and macOS in `Package.swift` or the podspec.
- In the app it has 6.6 MB on Android with arm64 and 4.3 MB with arm32, 7.0 MB on iOS, and 15.2 MB on macOS, where it is made for
  two kinds of processors. Packed, as people download it, that is between 2.7 and 3.8 MB for Android, Linux and Windows.
- Those for 64-bit Android are made for pages of 16 KB, as Google Play wants: `readelf -lW` says 0x4000 for each LOAD segment,
  as for all other libraries in the app. The one for arm32 has 0x1000. Devices with larger pages have only 64 bits.

`pdfrx` from the same author has a viewer on top of that, but we need one for DjVu as well, with diagrams that can be
tapped. It would also bring packages that open links and get files from the internet, and the contents of some damaged
files would keep it busy for ever. What we use of PDFium is about twenty functions, all in `pdf_pages.dart`.

### DjVu, read by our own code

DjVuLibre is the only complete library for this format, and its licence goes with ours. But nobody offers it ready for all
five systems, so we would have to build it for each. It is written in C++, where a damaged file can do more than fail, as
[CVE-2025-53367](https://nvd.nist.gov/vuln/detail/CVE-2025-53367) has shown. So `lib/documents/djvu` reads these files in
Dart, in the same isolate as PDFium. It was written from the public
[specification](https://www.epapyrus.jp/docs/techinfo/DjVu3Spec.pdf). Where that leaves something open or has a misprint, we
do what gives the same pixels as DjVuLibre.

| File | What it reads |
| --- | --- |
| `djvu_file.dart` | the parts of a file, and where they are |
| `zp_decoder.dart` | the bits of everything that is packed (ZP) |
| `bzz.dart` | texts (BZZ) |
| `jb2.dart` | ink in black and white, and the letters that several pages share (JB2) |
| `wavelet_picture.dart` | paper, photos and the colours of the ink (IW44) |
| `djvu_page.dart` | puts these together in the size that is wanted |

- Masks and pictures have the same pixels as in DjVuLibre 3.5.28, and two checksums in `test/documents/djvu_test.dart` hold
  them to that. Where a layer has fewer points than the page, ours are stretched in a slightly different way.
- Pictures that are narrower or lower than about 110 points differ: there, DjVuLibre does not follow the specification,
  and is further from the original.
- A file says how large everything is, and a few bytes can stand for millions of points. So each step counts what it costs,
  and ends with the message about a damaged file when that is more than any book needs.
- Not supported, because hardly any file has it: masks packed as a fax (`Smmr`), layers packed as JPEG (`BGjp`, `FGjp`), and
  books whose pages are in files of their own. Such pages stay empty, and such a book is not opened.

### archive and html for ePub

An ePub is a zip file with web pages. `archive` is the usual package to unzip, and `html` from the Dart team reads pages
that are not quite right, as browsers do. What is in them becomes our own widgets. A web view would run scripts, load
things from the internet, and is not there on every system.

### pdf for sheets, and our own layout

The `pdf` package writes the file: pages, lines, shapes, and only those letters of a font that are used. It is Dart, so it
is the same on all systems and needs no device in a test. We do not use its widgets. They could not be shown on the
screen without another package, which renders the finished PDF, and comes with a library for each system. Our layout
is a few hundred lines, and the preview follows every change at once. `path_parsing` reads the shapes of the pieces for
the screen. The `pdf` package needs it anyway.

Each system would print for us in its own way, and that would be code for five of them. Everybody has a program that prints
a PDF, and it can be sent to a whole class. *Reconsider* if people ask for a button that prints.

### A font for the pieces in moves

Systems draw the chess characters of Unicode in different ways, or as emoji. Six characters of DejaVu Sans are
13 KB and look the same everywhere. They are always the solid ones: outlined pieces are hard to tell apart
when they are small. Copied PGN has letters, as the standard asks. `tool/make_figurine_font.py` makes the font.

### One package

Folders with a test on their imports give the same boundaries as separate packages, without a pubspec
and version for each. *Reconsider* if another app wants to use a part.

### Riverpod, without code generation

It replaces dependency injection and state management in one, needs no `BuildContext`, and is easy to
override in tests. Lichess Mobile uses it too. We write providers and data classes by hand: there are
few, and it saves a build step. *Reconsider* when writing `==` and `copyWith` becomes a chore.

### go_router

Maintained by the Flutter team. Keeps the state of each destination, and gives every screen an address
for links and tests. The Navigator alone would mean writing that ourselves.

### The material_ui package instead of `package:flutter/material.dart`

Flutter has moved its Material widgets to a package of their own, and the copy in the SDK is
deprecated from version 3.50. Starting with the package saves a migration. Two things to remember: import
`package:material_ui/material_ui.dart`, and list the localisation delegates as `lib/app/app.dart` does. The
generated `AppLocalizations.localizationsDelegates` belong to the old copy.

### shared_preferences for settings

It uses what each platform offers. Settings are few and small. The newer `SharedPreferencesWithCache`
interface reads without waiting, and only the names we list.

### sqlite3 for games

It brings the same SQLite to every platform. We had planned to put drift on top of it, but for a few
tables that means a build step and a thousand generated lines to save a page of SQL. Its calls do not wait
for another thread: reading a thousand games takes a few milliseconds, and widgets never have to show that
they are loading. *Reconsider* when a query takes longer than a frame.

### Texts in .arb files from the start

Even with English only. Adding translations later is cheap; finding every text in the code is not. The
Dart code is generated by `flutter pub get` and not in Git.

### Our own palette and typeface

Colours generated from a seed make every app look alike. Ours take the petrol of our first board, and leave
red, orange and green to chess, where they will mean something. Atkinson Hyperlegible Next keeps
similar characters apart, which helps with notation such as `Bb8`.

The other colours of the app, among them the blue that it starts with, are the same palette with another hue.
`AppColors` keeps the luminance of each colour, and with it every contrast, so one palette has to be right
and not ten.

### Our own channel to save a file on phones

file_selector asks where to save a file on desktops, but not on phones. The plugins that do bring much more
than that. The few lines in `MainActivity.kt` and `AppDelegate.swift` use the dialogs of the systems, which
need no permission.

### Our own channel for pictures, and image_picker for the camera

The clipboard of Flutter knows only text. There are packages for pictures on the clipboard, for dropping files and for
sharing, but together they would bring three more sets of native code, and each has gaps, such as no copying on Linux. All
of it is about a hundred lines for each system, in `Pictures.kt`, `AppDelegate.swift`, `MainFlutterWindow.swift`,
`pictures.cpp` and `pictures.cc`. Every system says the same with it: here is a file, or here is its content.

For the camera and the photos there is `image_picker` from the Flutter team. It opens the apps of the system, so we need
no permission for the camera, and see only the photo that the user chooses. It also brings back a photo that was taken while
Android had closed our app.

On Windows, a program can read the screen without asking, and leave its own window out. macOS and Linux want the user
to allow it in the settings first, or ask with a dialog each time, and phones do not let an app do it in this way. A
screenshot that is pasted or shared does the same there.

Android starts a small activity of its own for a picture that is shared with us, and not the one of the app. Otherwise
the app could run twice, once in the other app, and both would write to the same files. Any app can start that activity with
anything, so it hands on what it gets without looking at it, and the app says so if it cannot be read.

`integration_test/pictures.dart` tries all of this on the real systems. What another program or the user does there comes from
`tool/android_user.py` on an emulator of Android, from `tool/drop_file.py` on Linux, and from the system itself on Windows and
macOS. That opens windows and moves the mouse, so it only happens with `--dart-define=ALONE=true`, as in CI. On Windows the
test also keeps what RookLab and Windows itself take of the screen in `build/screens`, and CI offers both when it fails.

### The runners remember the window

Flutter has no way to place its first window. The runner of each desktop creates that window, so it also puts it
where it was, before it is shown, and we need no plugin. Windows keeps the placement in the registry, and macOS
has a function for it. On Linux the size is in a small file. The place is not kept there, because Wayland does
not let apps choose it.

## Testing

| What | How |
| --- | --- |
| Rules of chess | published node counts ([perft](https://www.chessprogramming.org/Perft_Results)), and an example for each rule and exception |
| Features | through the real app with taps, drags and keys, with only the platform replaced |
| Layout and accessibility | every screen, at six sizes, in both themes and with three text sizes |
| Architecture, licences, versions | tests that read the source |
| The statistics | each event by doing in the app what it is about, and that STATISTICS.md and the privacy policy tell of it |
| Error reports | by breaking things in the app, and that nothing of the user is in any of them |
| The platform | `integration_test`, in CI on Android, iOS, Linux, macOS and Windows |
| The website | that everything it links to exists, and that the captions of the film are what stands below it |

Of every folder in `lib`, the tests have to run 98% of the lines. `tool/coverage.dart` checks that in CI. It looks at
each folder by itself, because a total hides a folder that hardly any test looks at: before we did that, a total of 95%
had one at 74%. A few files need a program, a loudspeaker or a browser. They are listed in that tool and left to the
integration test, which has no goal in lines: what counts there is that they work on every system. Only that a page opens
in the browser is not tested anywhere, because that would happen on the screen of whoever runs the tests.

The tests use the app's own typeface: Flutter's test font is much wider, so layouts would differ from the
real ones.
