# Plan: features from the screenshots that RookLab does not have yet

Eight screenshots of another chess app, compared with the code of RookLab 1.8.0 on 29 December 2026. The app
is probably Chessis: the features match what [research.md](research.md) says about it, but the pictures show no
name. RookLab takes the ideas, and makes its own texts, icons and examples.

## What is missing

"Partly" says what is there already.

**Ways to play**

- Two players on one device, with their names
- Turning the board, or only the pieces, to the player who moves
- Two players over Bluetooth
- Engine against engine. *Partly:* only as a tool for developers, `tool/bot_match.dart`
- A clock with any time. *Partly:* six fixed times
- Pasting a FEN or PGN as the start. *Partly:* only by way of the Board screen

**While playing**

- Pre-moves
- An evaluation bar, with or without a number. *Partly:* the bar exists for analysis, not in a game
- A mode without any help
- A bot that resigns when it is lost, and a bot that offers a draw
- Playing on from an earlier move, after a question
- A record against every bot, and a way to reset it

**Coach**

- Pausing at a blunder or a missed win, and at a mistake
- Explaining your move, and the bot's reply. *Partly:* the report explains moves, a game does not
- How good the bot's moves are. *Partly:* only yours are judged

**Threats**

- Undefended pieces, mate threats, discovered attacks. *Partly:* the best move of the other side, and only on the
  Board screen
- Separate switches for playing, analysing and retrying mistakes
- A marked square, and a colour of your choice for the arrows
- An introduction with examples

**Key elements**

- Pins, kings that can be checked, unsupported pieces, backward, isolated and passed pawns, mobility, trapped
  pieces
- The same three switches, a choice of what to show, and an introduction

**Engine and reports**

- Choosing the engine
- Saving power, with at most 5 seconds for each position. *Partly:* "Low" uses one thread, but has no time limit
- Going on while the app is in the background
- A limit of nodes
- Quick and Deep reports, limited by depth, time or nodes. *Partly:* one depth for all reports
- The exact number of threads, and the size of the memory. *Partly:* Low, Half and Full, and the memory follows
- Syzygy tablebases

**There already:** one to five lines of the engine, comments on your moves, average centipawn loss, hints, taking
back, claiming a draw.

## Order

| Release | Version | Size |
| --- | --- | --- |
| 18. Coach | 1.9.0 | medium |
| 19. Playing against bots | 1.10.0 | medium |
| 20. Threats and key elements | 1.11.0 | large |
| 21. Two players, and bot against bot | 1.12.0 | large |
| 22. Engine and reports | 1.13.0 | medium |

First what teaches the most, then what needs more rebuilding. Release 18 is the best start because the app already
judges your move before the bot answers. Electronic boards, now listed as 1.9.0, move behind these.

None of the five needs a new package or a new permission. Bluetooth, and analysis in the background on Android,
do. They are at the end, because they need a decision first.

Every release is finished as [ROADMAP.md](../ROADMAP.md) says. New pages join `test/support/every_screen.dart`, so
that the tests look at them at every size.

## Release 18: Coach

**What you get**

- The game pauses when you blunder or miss a win. The clock stands still, a red arrow shows the answer that makes
  the move bad, and a sentence says why. Then you choose: *Take back*, *Show the best move* or *Play on*
- The same for mistakes, an explanation of every move of yours and of the bot, and how good the bot's moves are
- The evaluation bar, and a number with it
- "Without help", chosen before the game: no hints, taking back, comments, coach or bar until it is over

At first only the pause at blunders is on, with a switch right there to turn it off.

**Steps**

1. A page "Help while you play" with the switches, opened from the setup of a game and from the settings.
2. `PlayController` remembers what the engine said about every position of the game, not only the last one
   (`_help`). Missed wins and the bot's moves can then be judged without another search whenever comments or the
   pause are on.
3. The pause. `_letOpponentPlay` waits for `_reviewLastMove` before the bot thinks, and that is where the game
   stops. *Take back* exists and gives the time back. The review must also run when comments are off but the pause
   is on.
4. The explanations. `explanation_words.dart` moves from `features/games` to `exercises`, because features may not
   use each other.
5. The bar. `BoardLayout` has a place for it, but only 6 to 12 pixels thick, so the number goes into the row above
   the board.
6. "Without help" becomes part of the saved game, so that restarting the app does not get around it.

**Tests:** a blunder pauses and an inaccuracy does not; a missed win pauses; a game that is lost anyway does not
pause at every move; the clock shows the same after the pause; "without help" leaves no way to get help, also after
a restart; without Stockfish the game goes on without the coach.

**Watch out:** the bot answers only after the review, which takes up to about a second for each position. That is so
today with comments on, and will now also be so with only the pause on.

## Release 19: Playing against bots

**What you get**

- Pre-moves
- Any clock, from 1 to 180 minutes and with 0 to 60 seconds for each move
- A pasted FEN or PGN as the start
- Playing on from an earlier move. The app asks first, unless you switch that off
- Bots that resign (off at first) and offer draws (on). You can offer one too, which is my addition
- Your record against every bot, and a way to reset all of them

**Steps**

1. Settings with free values. `Setting` only knows a fixed list of choices, so it gets a second kind that reads,
   checks and writes a text. The clock needs it now, and the names of players in Release 21.
2. The clock, and pasting. `load_dialog.dart` moves from `features/board` to `notation`. A PGN starts at its last
   position.
3. Pre-moves. chessground has them, and keeps a waiting move when the position changes. `BoardView` has to know
   your side (now both sides may move), take input while the bot thinks, and play the waiting move if it is still
   legal. A pause of the coach drops it.
4. Playing on from an earlier move. `play()` refuses that today. It will cut the moves and the times at that place,
   as `takeBack` does.
5. Resigning and draws, judged by Stockfish while you think. To begin with: a bot resigns when you have 97% of the
   winning chances (about nine pawns) on three turns in a row, and offers a draw after move 40 when it has been
   level within a third of a pawn for eight turns. Games between bots will show whether these numbers are right.
   There is no text yet for a bot that resigns: today it is always "You resigned".
6. Records in a new table with one row for each game, not with counters, so that restoring a backup cannot count a
   game twice. The update fills it from the games that are in the library already. Games from a position that
   somebody set up do not count.

**Tests:** pre-moves that are legal, no longer legal, promote, or lose their piece; resigning and draws with an
engine made for the test; the new table on a database of version 1.8.0; restoring the same backup twice.

**Watch out:** the new table is a new version of the database, which older versions of the app cannot open. And
every board in the app is a `BoardView`, so pre-moves stay off everywhere else and need a try on a real phone.

## Release 20: Threats and key elements

**What you get**

Marks on the board with a switch for each kind, and three switches for where: playing, analysing, retrying
mistakes. All are off at first. Never in puzzles, where they would give the answer away, and not in games without
help.

| Threat | When it is shown |
| --- | --- |
| Undefended piece | The other side wins something by taking it, with everything that can take back |
| Mate threat | The other side could mate in one move if it were its turn |
| Discovered attack | A piece can leave, and the one behind it attacks something |
| Best move | What Stockfish would play for the other side (exists) |

| Key element | When it is shown |
| --- | --- |
| Pin | A piece cannot leave without giving up the king or something more valuable |
| King in reach | The other side can give check with its next move |
| Unsupported piece | Nothing of its own side protects it |
| Backward pawn | The pawns beside it are all ahead, and an enemy pawn guards the square in front |
| Isolated pawn | No pawn of its own side on the files beside it |
| Passed pawn | No enemy pawn ahead of it, on its own file or beside it |
| Mobility | How many safe squares a piece has |
| Trapped piece | It has no safe square at all |

**Steps**

1. The rules, in a new folder `lib/marks` with a row of its own in the table of ARCHITECTURE.md: a position goes in,
   squares come out. Pins and exchanges come from `Attackers`, which the bots use, discovered attacks from
   `tacticOf`, trapped pieces from `mistake_cause.dart`.
2. The best move of the other side. `threat.dart` moves there from the Board screen, and gets the position from
   whoever asks.
3. Drawing. `BoardView` gets a list of marks: circle, symbol, frame, arrow. chessground can draw them as it is.
4. The switches on the Board screen, in the report, in games and when retrying mistakes.
5. Two introductions, with positions of our own on a small board.

**Tests:** a list of positions with the expected squares for every kind; the same positions with colours swapped;
no marks in puzzles; how long it takes, in `tool/measure.dart`.

**Checked already**

- Only the best move needs the engine. A draft of the most expensive rules took 0.1 to 1.3 ms for a position on a
  PC. A phone still has to be measured.
- `canBeWon`, which explains moves today, is too simple for undefended pieces. It overlooks a rook that two rooks
  attack and one rook defends. `Attackers.lossOn` finds it.

**Watch out:** too many marks help nobody. Every mark needs a symbol, not only a colour, and the same in words for
screen readers.

## Release 21: Two players, and bot against bot

**What you get**

- A choice before the game: against the computer, two players, or bot against bot
- Two players: names, clock, start position, Chess960. After a move nothing turns, or the board, or the pieces for a
  phone that lies between you. One choice instead of two switches, because together they would cancel each other out
- Bot against bot: any two opponents, with pause, single steps and speed

**Steps**

1. Rebuild without any visible change: `GameSetup` holds a player for White and one for Black, a person or an
   opponent, instead of one opponent and the side of the user. All existing tests must still pass.
2. The saved game gets version 2. Version 1 stays readable, so an unfinished game survives the update.
3. Two players: setup, results ("White wins"), taking back one move, and the library without "I played".
4. Turning. chessground can turn the pieces (`PieceOrientationBehavior.sideToPlay`). The name and the clock at the
   top turn with them.
5. Bot against bot. Both may need a download. Draws are claimed by themselves, and move 150 ends the game, as in
   `tool/bot_match.dart`. It only goes on while you watch, and does not count for your record.

**Tests:** old saved games; each kind of game from start to end; two levels of Stockfish against each other, which
share one engine; the turned clock at large text sizes.

**Watch out:** this is the largest change to the code of a game, so step 1 is a pull request of its own.

## Release 22: Engine and reports

**What you get**

- Quick and Deep reports, each with its own limit: depth, time for each move, or nodes
- Saving power: one thread, and at most 5 seconds for each position
- A limit of nodes, the exact number of threads and the size of the memory, under "Advanced"
- On desktops, analysis that goes on while the window is hidden
- On Windows and Linux, a folder with tablebases, and an engine of your own for analysis

**Steps**

1. `EngineTask` learns about nodes. The limits for live analysis and for saving power use it.
2. The two reports. The analysis of a game stores its limit, because retrying mistakes judges with the same one. That
   is a new version of the stored analysis, and the old one stays readable.
3. Threads and memory. Low, Half and Full stay as the simple choice.
4. Hidden windows. `analysis.dart` stops the engine there today, and will only do so on phones.
5. Tablebases. Stockfish knows them already (`SyzygyPath`). The files are about 939 MB for up to five pieces and
   about 150 GB for six ([sizes](https://www.chessprogramming.org/Syzygy_Bases)). Stockfish reports a win that it
   finds there as about 200 pawns, so the app has to say "won" instead.
6. An own engine, only for analysis. Bots, hints and comments stay with Stockfish. It gets only the options that it
   says it knows, and one that hangs or crashes must not stop the app.

**Tests:** engines made for the test that know few options, answer nonsense or stop; old analyses; the words for a
tablebase win.

**Watch out**

- The paths of an engine and of tablebases must stay out of the backup, which takes every setting today. Another
  computer does not have them.
- Phones cannot start other programs. The only choice there would be Stockfish with its large network, which is
  left out of the app on purpose. Measure first whether it finds more on a phone in the same time.
- On a Mac the app runs in a sandbox, so no engines of your own, and tablebases need a try first.

## What needs a decision

**Two players over Bluetooth.** It needs the permission "Nearby devices" on Android, similar questions on iOS and
macOS, and another look at the answers about data safety on Google Play. Electronic boards talk over Bluetooth
too. *Recommendation:* decide on both together, and use one package for both.
[bluetooth_low_energy](https://pub.dev/packages/bluetooth_low_energy) has the MIT licence and lists all five
platforms. Testing needs two real devices. The same game over Wi-Fi would be the alternative.

**Analysis in the background on Android.** It needs a service with a permanent notification, and Google Play wants
a [declaration with a video](https://support.google.com/googleplay/android-developer/answer/13392821). One of the
types for it may run for [six hours a day](https://developer.android.com/develop/background-work/services/fgs/timeout).
*Recommendation:* desktops in Release 22, Android not for now.

## Left out

A switch for average centipawn loss. RookLab always shows it, with an explanation, and nobody is worse off for it.

## What the screenshots do not show

What is behind *Vs Bot*, *Engine vs Engine*, *Bluetooth*, *Choose engine*, *Game Analysis Settings* and *What to
show* for the key elements. Screenshots of those would help before Releases 20 to 22.
