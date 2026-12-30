# Plan: finding your way

RookLab 1.11.0, looked at on 30 December 2026 on phones (360 × 640 and 412 × 915, also sideways), tablets (820 × 1180,
also sideways) and desktops (1440 × 900, and the main pages at 1366 × 768, 1920 × 1080 and 1000 × 700). The tests drew
about 1,300 states. All numbers here come from those pictures, from the code, or from running it. Sizes are in logical
pixels. Version 1.11.1 looks the same.

Nobody was watched using the app, and it was not tried on a real device. So this plan knows what is on the screen, but
only guesses what people do with it. [How we will know](#how-we-will-know) is there to find out.

What RookLab can do is not the problem. It is hard to see what it can do, and what to do next.

## Order

Every step is a pull request of its own, or several, and can be merged by itself. Where one needs another, it says so.

| Step | What | Where | Size | Needs a decision |
| --- | --- | --- | --- | --- |
| 0. What is wrong today | Five texts, numbers and switches that do not say or do what they should | everywhere | small | |
| 1. Who you are | Asked when a player is added, and on the pages that need it | everywhere | small | |
| 2. What is due | One button for all of it, and the rest in groups | everywhere | medium | |
| 3. Names on buttons | A sign alone only where everybody knows it | everywhere | medium | |
| 4. Advice with a button | "Work on this first" leads to the work | everywhere | small | |
| 5. A hint in puzzles | The piece first, then the move, and what it costs | everywhere | small | yes |
| 6. The switch of the engine | Off looks like off | board | small | |
| 7. Your own puzzles at once | Train them without deciding about each one first | everywhere | medium | yes |
| 8. Names in the bar | Where the screen is high enough | phone | small | yes |
| 9. Moves in sight during a game | In the room that is empty today | phone | medium | |
| 10. The verdict on every tab | One line about the move, in the report on a game | phone | small | yes |
| 11. Settings with an index | A page for each part | everywhere | medium | |
| 12. A narrow rail | More room for the board and the panel | tablet, desktop | small | yes |
| 13. Using the width | Players beside their games, and choices in two columns | tablet, desktop | large | |
| 14. The keys of every page | F1 everywhere | desktop | small | |
| 15. Small things | Eighteen of them | everywhere | small each | |

Step 0 can go out at once. Steps 1 to 3 come first because they help everybody from the first minute: without step 1,
two of the pages under Training stay empty. Step 13 is the only large one, and is easier after 2 and 11, because it
puts their groups side by side. Step 15 fits in between at any time.

Every step is finished as [ROADMAP.md](../ROADMAP.md) says. New pages join `test/support/every_screen.dart`, so that
they are looked at in every size, both themes, and with text at twice its size. No step needs a new permission, a new
package or a change to the database.

## Step 0: What is wrong today

The first four were seen by running the app. The fifth is from the code.

1. *"This is me" cannot be taken back.* Switching it off clears the mark on the player, but not in their games. With 12
   analysed games, all 12 still had a side afterwards, and all 24 mistakes were still there to be trained. `setUser` in
   `lib/storage/game_table.dart` needs its opposite, which resets `mistakes_taken` and `facts` as `setSide` does. Then
   `trainingProvider` takes the mistakes away by itself, as it does when somebody chooses "Neither" in a report.
2. *"1 to repeat today" stays after a repertoire is deleted,* although there is nothing left to train. `due` in
   `TrainingState` counts every position that is stored. It should count those that a repertoire still has, as
   `positionsIn` does.
3. *"24 to repeat today" leads to "Mistake 1 of 20".* No more than 20 at once is right, but the page does not say so.
   After the last one, the button should go on with the other four instead of ending the training.
4. *"It comes back, so that you can try again"* is what a missed puzzle says. It does not: `choosePuzzle` leaves out
   every puzzle that was tried, until there are no others. `PuzzleScreen` has to give `seenText: l10n.puzzleSeen`, as
   the training of whole lines does already.
5. *Traps that are due* are marked on their own page, but the page before it only says "3 of 22 learnt".

**Tests:** one for each, in `players_test.dart`, `repertoire_test.dart` and `training_test.dart`. For the first one
also: a side that was chosen in a report for another player stays, and a backup from another device.

**Watch out:** a game does not remember whether its side was chosen in a report or came from "This is me". Taking it
back clears both, if the name is the same. That is right, because both said the same thing.

## Step 1: Who you are

"Your mistakes" and "What your games say" stay empty until RookLab knows which player you are. It learns that from
"This is me", a small button on the page of a player. Nothing asks for it when you add yourself. The two empty pages
explain it in a sentence, but their only button leads to Games, and the rest is up to you.

**What you get**

- The dialog that adds a player asks whose games these are: "Mine" or "Somebody else's". As long as nobody is marked as
  you, "Mine" is chosen already
- The two empty pages ask "Which of these is you?" and list your players. One tap, and the page fills
- Names from files are in that list too, the most frequent first
- Without any players, the same place has "Add yourself"
- "Add a player" ends with "Add", and no longer with "Show the player"

**Steps**

1. *One place for it.* `_setIsUser` in `player_screen.dart` marks the player, sets the side in their games and counts
   `games:player_claim`. It becomes a function that all three places use. Step 0 comes first, so that a wrong answer
   does no harm.
2. *The dialog.* `showAddPlayerDialog` returns whose games they are, next to the player. A name that does not exist on
   the site must not be marked. So `PlayerGamesController` marks it when it remembers the player, after the first answer
   from the site. Correcting a wrong name keeps the choice.
3. *The empty pages.* A widget in `features/games` has the list. `MistakesScreen` and `InsightsScreen` belong to other
   features, so `app_destination.dart` hands it to them, as it does with `boardMenu`.
4. *Names from files.* The five names that occur most often in games without a side, with the number of games.
5. *Then analysing.* If none of the games is analysed, the next button is the one that the insights have already:
   "Analyse 20 games".

**Tests:** marked in the dialog, on each empty page, and not at all; a name that does not exist, and its correction; a
second account; a player who was somebody else before; only games from files; what usage counts. Existing tests that
change: `players_test.dart`, "without mistakes, there is a way to the games" and "leads to the players if there is
nothing to analyse".

**Watch out:** somebody who adds a famous player first, and overlooks the question, gets that player's mistakes to
train. The page of the player shows "This is me" switched on, and switching it off has to undo everything.

## Step 2: What is due

On a phone, the Training page has ten entries that look alike. What is due today is a small line in up to three of
them, and each has a training of its own.

**What you get**

- **One card at the top:** "12 to repeat today", below it "6 mistakes, 4 openings, 2 positions", and one button,
  "Start". If nothing is due, it says so, and the button is "Solve puzzles"
- **One training for all of it:** first the mistakes, then the openings, the positions of your repertoire and the
  traps. It counts from 1 to 12, can be left at any time, and ends with how it went
- No more than 20 at once. After that you choose: "6 more", or enough for today
- **The rest in groups,** with headings: Puzzles (Puzzles, Streak, Storm, from your games), Your games (Your mistakes,
  What your games say) and Openings (Opening explorer, Your repertoire, Opening traps)
- Your progress as the last line of the card, such as "5 days in a row". It leads to the page with all of it

**Steps**

1. *One number.* A provider in `lib/training` lists what is due, of all kinds, in the order in which it is trained. It
   leaves out what cannot be trained: positions that are in no repertoire any more, and mistakes in games without an
   analysis. The card, the entries and every training use it, so that a number and what follows it cannot differ.
2. *One training.* A page at `/training/today`, in `features/training`. `ExerciseView` and `PracticeView` do the work.
   Both are in `exercises`, and the positions of a repertoire only need `training`, so no feature uses another.
   `PracticeView` counts its own mistakes today. It has to take the number to begin with and the total, and to say when
   it is through.
3. *Leaving.* Every result is stored when it is known, as now. Whoever stops after the third finds the rest there.
4. *The groups* in `training_screen.dart`, with headings for screen readers. `StreakAndStorm` is not above everything
   else any more. Puzzles from your games still come later as long as there cannot be any.
5. *Names.* The entry "Openings" becomes "Opening explorer", which that page is called already. "Openings" is only the
   heading.
6. *Counting.* `areaAt` in `usage_watcher.dart` has no area for the new page, as for others that only lead somewhere.
   The exercises count by their kind, as they do now.

**Tests:** everything due, nothing due, 26 due; one position in two repertoires, which counts once; a repertoire that is
deleted and a game that is analysed again in the middle; leaving and coming back; midnight. "puzzles from own games come
first once there can be some" holds today's order and changes.

**Watch out**

- `readMistake` reads a whole game and makes its report. The card must not do that for every mistake only to count.
  Whether a game is analysed is in the list of the library already.
- An opening that is new is shown first and asked afterwards. That is one of the twelve, not two.
- Each kind keeps its own training, for those who only want openings today.

## Step 3: Names on buttons

Over all its pages, the app has 66 different buttons on a phone that are only a sign. Many of them everybody knows. But
the grid at the top of three pages opens a menu for the board. During a game all buttons have names, and when it is
over, a + stands for "New game" and a grid for "Open on the board". In a report, « and » mean "Previous mistake" and
"Next mistake", while the same » means "Look further ahead" at the engine. The names are there, but only for those who
hold a button down or wait with the mouse.

**What you get:** a sign alone only where it is known everywhere: back, close, search, more, undo, redo, the arrows for
moves, turning the board, play and pause, the star, and + and − next to a number. Everything else has its name beside
or below it.

**Steps**

1. *A test that holds the rule.* `test/app/usability_test.dart` visits every page already. It gets a list of names that
   may stand without text. The list starts with all that there are today, and can only get shorter. The rule itself
   goes into [ARCHITECTURE.md](../ARCHITECTURE.md), under "Accessibility".
2. *Games.* "Add a player" and "Import games" become buttons with names below the list, as they are on the empty page.
   The folder at the top goes, because "Other games" is in the list.
3. *The board.* `BoardMenu` says "Board" next to its grid, on Training, Games and Books.
4. *After a game.* `_AfterGame` in `play_game.dart` uses `_Action`, as the game does until then: New game, Rematch,
   Open on the board, Analyse. Back and Forward stay too. Today they disappear when the game ends, just when
   somebody wants to go through it.
5. *The report.* « and » leave the row of arrows and go to the text about the move, with "Mistake 2 of 5" between them.
   That explains them. Beside or below a larger board this is `ReviewPanel`. On a phone it is the line from step 10, and
   until that is there, they stay where they are.
6. *What your games say.* "Openings" and "Ratings" become buttons with names at the top of the overview, as they are on
   the page of a player.
7. *Puzzles.* One button, "All themes", instead of two signs. Its dialog also leads to the other collections.
8. *Books.* "Previous game" and "To the start" look nearly the same, side by side. The buttons for games move to "Game
   3 of 24" in the header, which explains them. Five are left below the board.
9. *One sign, one meaning.* "New game" is `add` in Play and `restart_alt` on the board. It becomes `add` in both. "Look
   further ahead" gets another sign than "Next mistake", and Games another than "Analyse" (step 8).

**Tests:** many find these buttons by their tooltips: `navigation_test.dart`, `games_test.dart`, `players_test.dart`,
`play_test.dart`, `records_test.dart`, `usage_test.dart` and `every_screen.dart`.

**Watch out:** names need room. Each of these pages has to work at 360 wide with text at twice its size, which
`usability_test.dart` checks. If it does not fit, the button goes onto a line of its own, and does not lose its name.

## Step 4: Advice with a button

"Work on this first" says what costs you the most points and what to do about it. Its only button is "See the games".
Practising is one page further on, and for an opening there is no way at all.

**What you get:** the first button does what the advice says.

| The advice is about | The button |
| --- | --- |
| One mistake that loses the game, missed mates, hurry, a weak part of the game | Practise these |
| An opening that goes worse than the others | Open this opening |
| Won games that were not won, and giving up too early | Play one of them on |

"See the games" stays, as the second one.

**Steps**

1. *One place that knows it.* `topic_screen.dart` has `isAboutMistakes`, `isToPlayOn` and the start of the practice.
   They move to a file that the card uses too. A `switch` over `Finding` makes sure that a new one gets a button.
2. *Practising* starts at once with up to 10 moments, as on the page of a topic, and closes to where it was opened.
3. *Playing on* takes the latest of these games, with `playFromProvider`.
4. *The opening.* The explorer belongs to another feature. So there is a provider without a value, like
   `openOnBoardProvider`, that `app/connections.dart` fills in. `weakOpening` knows the name and the side.

**Tests:** a button for each `Finding`; the card on the page of another player; an opening that is not in the book,
which leaves "See the games" as the only button. "names what costs the most, why, and what to do about it" changes.

## Step 5: A hint in puzzles

Whoever is stuck can only press "Show the move". That costs 60 to 70 points at the beginning: in three tries, the first
puzzle took the rating from 1000 to 938, 934 and 928. Nothing says so before.

**What you get**

- "Hint" names the piece: "Look at your knight on f3", as in a game against the computer. Asked again, it shows the move
- What it costs is there before you press it, next to your rating
- The same for puzzles from your games, mistakes, openings, your repertoire and traps. Streak and Storm have none,
  because they follow the rules of Lichess

**Steps**

1. *The words.* `_pieceHint` moves from `play_message.dart` to `notation`, which `exercises` may use.
2. *The exercise.* `Exercise` remembers that there was a hint, which is not the same as `hasFailed`. `ExerciseView` and
   `PracticeView` say how it went in one of three ways: found, found with help, not found.
3. *One button.* "Hint" becomes "Show the move" once it was pressed. So there is no more to fit in than today.
4. *What it counts.* See [What needs a decision](#what-needs-a-decision). What comes back in a few days comes back
   tomorrow after a hint, because it was not known.
5. *Saying so.* Before the first move, the line with the rating says: "Your rating: 1000. A hint leaves it as it is. A
   wrong move or seeing the move lowers it."

**Tests:** a hint at the first move and at a later one, for castling and promotion, after a wrong move; the rating and
the day on which it comes back; no hint in Streak and Storm; what usage counts. `is_solved` keeps its meaning, "right at
once, without help", so STATISTICS.md does not change.

## Step 6: The switch of the engine

`_EngineSwitch` on the board has two colours. Off, it is filled with the colour that marks the open page in the
navigation. On, it has the colour of the main button of a page. Both look like on. On a sideways tablet there is no
room for its name, and all that is left is the picture of a chip.

**What you get:** off is an outline, on is filled like every other choice in the app, with a tick. The name is always
there.

**Steps**

1. *Colours.* On: `primaryContainer`, as in the theme for `SegmentedButton`. Off: no fill. Both forms of the switch.
2. *Room.* The switch needs about 97. Beside five buttons for fingers there are 72 on a sideways tablet, and 88 without
   the rail (step 12), so that alone is not enough. If it does not fit, "Flip board" goes into the menu, which leaves
   120. The form without a name goes.

**Tests:** both states at every size, with text at twice its size; the contrast of the outline; "Flip board" is always
in one of the two places. `engine_test.dart` and `keyboard_test.dart` in `test/features/board`.

## Step 7: Your own puzzles at once

New puzzles from your games wait under "New" until you decide about each of them. Only those that you keep can be
trained, and only they remember how it went. Whoever finds 40 puzzles has 40 decisions to make first.

**What you get**

- "Solve them" takes all puzzles that you have not left out, the new ones first
- After each one you can leave it out, and undo that. There is nothing else to decide
- Two lists instead of three: your puzzles, and those that you have left out

**Steps**

1. *Check first.* Go through 50 new puzzles from real games. If more than five are bad, the first look at them is worth
   its price, and this step is left out.
2. *What can be trained* is `ready` or `published`. The database and the backup stay as they are, and older versions
   can still read them.
3. *Results.* `own_puzzle_screen.dart` keeps the result of every puzzle, not only of `published` ones.
4. *The lists* in `own_puzzle_list.dart`, and the entry on the Training page, whose button trains at once.
5. *Said once.* "These games have not been searched for puzzles yet" is there twice today, next to the button and in
   the empty list.
6. *Keys.* L leaves a puzzle out, as now. K goes.
7. *Documents.* "Puzzles from the user's own games" in ARCHITECTURE.md, and the decision `keep` in STATISTICS.md, which
   nothing sends any more.

**Tests:** puzzles kept and left out by an earlier version, also from a backup; undo; nothing left to train. "puzzles
are found, kept, and solved" and "decisions have keys, can be undone, and nothing is lost" change.

## Step 8: Names in the bar

Since version 0.7.0 the bar at the bottom of a phone has only signs, to leave the room to the board. But at 412 × 915,
about 200 stay empty below a game. Only low screens need the room: at 360 × 640 there are 32 to 37 left. The sign of
Games is a chart, which also stands for "Analyse" everywhere, and the page behind it is called "Players".

**What you get:** names below the five signs on screens that are at least 700 high. "Games" is called the same in the
bar and on its page, with a sign that nothing else has.

**Steps**

1. *The bar.* The theme has one height and no names. `AppShell` chooses instead: 64 with names, or 56 without, as now.
   It goes by the size of the window and not by the room that is left, so that nothing changes when a keyboard opens.
2. *Games.* The sign in `AppDestination`, and the title in `GamesScreen`.

**Tests:** "the bar of a phone has only icons, which still have names" becomes two tests, one for each phone. The board
stays as large as it is at 412 × 915.

## Step 9: Moves in sight during a game

On a tablet, the moves are below the board during a game. On a phone they are on a tab of their own, while about 200
stay empty on the first one.

**What you get:** a line with the latest moves on the first tab. It can be moved sideways, and a tap leads to that
position. The tab with all moves stays. On low screens nothing changes.

**Steps**

1. *The line* in `notation`, next to `FlowingMoves` and made of the same parts, 48 high.
2. *Its place* in `play_tabs.dart`, above the messages, if there is enough left for them and the buttons. It goes by the
   room, not by the device.
3. *Giving way.* While the coach has paused the game (`isPaused`), the explanation needs all of it.

**Tests:** both phones; a long game; Chess960; looking back and returning to the game; the coach; two people on one
device, where the board turns; what screen readers say. "on a phone the moves are on a tab of their own" stays true.

## Step 10: The verdict on every tab

On a phone, a report opens with the tab "Report". Going from mistake to mistake there moves the pieces and says nothing.
What was wrong with the move is on the other two tabs.

**What you get:** one line below the arrows, on every tab: "9… b5 is a mistake. Best: Kd8", and below it, smaller,
"Mistake 2 of 5". « and » are at its ends, and a tap on it opens "Why?".

**Steps**

1. *The line* in `review_panel.dart`, 48 high whatever it says, so that nothing moves from one move to the next.
2. *Its place* in `report_screen.dart`, between the arrows and the tabs, where the window is narrow (`fillsWidth`).
3. *Not twice.* `ReviewPanel.inMoves`, the text inside the list of moves, goes.
4. *At the start* of a game it says "5 mistakes. Go through the moves, or tap the chart."
5. *Very little height.* It gives way when the tabs do.

**Tests:** "leads from mistake to mistake, and says what is wrong", "on a phone, it says what is wrong in the list of
moves" and "has the mistakes to practise in sight on a phone". The last one has to stay true.

**Watch out:** the tab "Report" had 37 to spare at 412 × 915. The line takes 48, so a little of the report has to be
scrolled to. Version 1.3.5 removed a panel of 92 from this place to make room. This is half of that.

## Step 11: Settings with an index

The settings are one list, almost five screens long on a phone. Backup, updates and feedback are at its end.

**What you get:** a short list. Each line says what is set, such as "Dark, Blue", and leads to a page: Appearance, Board
and pieces, While you play, Sounds and vibration, Engine, Downloads, Backup, Updates, Statistics, About. On wide
windows the list is on the left and the page on the right.

**Steps**

1. *A page for each part,* below `/settings`. The parts are widgets of their own already, so they only move.
   `/settings/marks` and `/settings/play` exist. "Threats and key elements" is on the page of the board.
2. *Lines* that are not there today on some systems, such as Updates, are not there in the list either.
3. *A new version.* The message at the start opens its page. `_goToUpdate`, which scrolls up and down until it finds the
   button, goes.
4. *The title* is in the app bar at every size. On wide windows it scrolls away with the content today.

**Tests:** `settings_test.dart`, `update_prompt_test.dart`, "the settings stay open when the window is resized", and
`openLicences` and `openFeedback` in `test/support/app.dart`. Each new page joins `every_screen.dart`.

**Watch out:** the privacy policy says that the switch is "in the settings, under “Statistics”", and that you can write
to us "at the end of the settings". So Statistics keeps its name and a line of its own, and About stays the last one.

## Step 12: A narrow rail

At 1440 × 900 the rail takes 208, while the panel beside the board gets 320, the least that it can have. On a sideways
tablet the panel has 320 as well, and "Black to move" needs two lines.

| Window | Board and panel today | With a rail of 80 | Without a rail |
| --- | --- | --- | --- |
| 1440 × 900 | 840 and 320 | 852 and 420 | |
| 1366 × 768 | 720 and 366 | 720 and 420 | |
| 1180 × 820 | 708 and 320 | as today | 772 and 336 |
| 1000 × 700 | 528 and 320 | as today | 608 and 320 |

**What you get:** a rail of 80 at every width, with names below the signs, as on tablets today. Where the width limits
the board, pages that have a board and a way back get along without it: the board, the report, exercises, openings and
books.

**Steps**

1. *The rail.* `_Rail` in `app_shell.dart` loses `isExtended`, and the logo above it loses its name.
2. *Without it.* `AppShell` knows the address of the page. A function like `areaAt` says which ones have a way back of
   their own. A game against the computer has none, so its rail stays. On a phone held sideways the height limits the
   board, so the rail stays there too.
3. *Documents.* "Layout" in ARCHITECTURE.md.

**Tests:** the way back from each page without a rail; the sizes in the table; turning a tablet on such a page.
`navigation_test.dart` expects a wide rail with the name "RookLab" on desktops, which changes.

**Watch out:** the rail comes and goes only from one page to another, never on the same page.

## Step 13: Using the width

So much of each page is empty on a desktop: Games 95%, What your games say 92%, Books 88%, a player 86%, Progress 86%,
Settings 84%, Training 81%, the choices before a game 81%. There are six widths for what is in the middle, from 560 to
1040, while titles are at the left edge of the window and buttons at the right one.

**Steps,** each a pull request

1. *One frame for pages* in `design`, with three widths: 560 for choices, 720 for text, 1200 for everything else. The
   title, the buttons at the top and the bar at the bottom keep to it as well. The button "Analyse" on the page of a
   player is about 1,150 wide today.
2. *Before a game,* from 800 on: opponent, strength and record on the left; side, clock, start and help on the right;
   "Play" below them. At 1366 × 768, "Without help" and "Comment on my moves" are out of sight today. A phone held
   sideways gets the same two columns, because it shows only the first two choices now.
3. *Games,* from 1000 on: the players on the left, and the page of the chosen one on the right. It opens with yours.
4. *Training:* the three groups from step 2 side by side, below the card.
5. *Settings:* the list and the page side by side, from step 11.
6. *What your games say* and *Progress:* two columns.
7. *Books:* the shelf in two or three columns.

**Tests:** every size, and text at twice its size, which goes back to one column. Making the window smaller with a
player open leaves that player open, with a way back.

**Watch out**

- A page goes by the room that it is given, not by the size of the window. Otherwise step 12 changes the columns.
- Lines of text do not get longer. Lines of more than about 75 letters are hard to read.

## Step 14: The keys of every page

F1 lists the keys of the board, and only works there. The report, books, openings, a game and puzzles from your games
have keys too. Hardly anything says so.

**What you get:** F1 or ? on every page lists the keys that work there. On computers, buttons say their key when the
mouse is on them. The same keys do the same everywhere: ← and → for moves, Home and End, ↑ and ↓ for mistakes, Page Up
and Page Down for games, and Enter for the main button of an exercise.

**Steps**

1. *One widget* instead of `CallbackShortcuts` in `report_screen.dart`, `book_reader_screen.dart`,
   `openings_screen.dart`, `played_screen.dart` and `repertoire_screen.dart`, and of what `play_game.dart` and
   `own_puzzle_screen.dart` have. It takes keys with their names, so that the list and the keys cannot differ. It
   belongs to `design`, which knows no texts, so it is given them.
2. *The dialog* moves out of `features/board` and shows what the page has given.
3. *What is missing:* End on the pages with openings, and Enter in exercises.

**Tests:** each page lists exactly its keys; letters in a text field are only text; ? on keyboards where it is somewhere
else. "has a list of all shortcuts" and "is not mentioned on a phone" stay true.

## Step 15: Small things

1. *Removing a player.* × is what stands out most in the row of a player. It goes into a menu, as for books, together
   with "This is me" (`_PlayerRow`).
2. *Whose page is it?* When the page of a player is scrolled, nothing says whose it is. The name comes into the app bar.
3. *One "Analyse".* While games are chosen, the button in `InsightSummary` gives way to the one at the bottom.
4. *The way back.* "What your games say" leads back to Games, also when it was opened from Training. It gets an address
   below `/training` too, as the marks have one below every page that leads there.
5. *One name for one thing.* "Progress" is a page about training and a tab about games. The tab becomes "Over time".
   "Openings" is the explorer, and also what somebody plays. That becomes "Openings played".
6. *The table of moves* in the openings has no headings. It gets one line: how often, and how often White won, drew and
   lost (`book_moves.dart`).
7. *Repertoires* are marked with ○ and ●, which look like something to choose. A white and a black king do not.
8. *"No finished games yet"* stands alone among the choices before a game. It goes until there is a first one
   (`record_tile.dart`).
9. *Files.* "Load a game or position" can only paste or type. It gets "Choose files", as "Import games" has.
   `load_dialog.dart` is in `notation`, which may not use `storage`, so the choice of a file is given to it.
10. *Holding an arrow.* On the board, → goes on while the key is held down. The buttons for it do not. They should, on
    every page with moves.
11. *The mouse wheel* over a board goes through the moves.
12. *Swiping* in the report goes through the moves, as no piece can be dragged there. Elsewhere it would get in the way
    of moving pieces.
13. *The next puzzle by itself,* as in Streak, for those who want it: a switch in the dialog with the themes. It is off
    at first, because what the puzzle was about is worth reading.
14. *Turning pages.* The halves of the board turn the pages of a book, and swiping leads to another game. Only the
    settings for reading say so. The reader says it once, when the first book is opened.
15. *One menu.* The page of a repertoire has two ⋮, one above the board and one below it.
16. *To the end* is missing in the openings (`OpeningControls`).
17. *One place for filters.* The page of a player has some above what the games say, and another above the list.
18. *The menu of the board* has 15 entries. "Analyse this game" and "Draw" become buttons with names where the panel
    has room, and what needs a variation is only there when there is one.

**Tests:** each brings its own. For 10 to 12: only one move for a short press, nothing at the end of a game, and no
scrolling of the page at the same time.

## How we will know

**Watching people.** Three to five who do not know RookLab, on their own phones, ten minutes each. Once before step 1,
and others after step 3. We say what to do, but not how, and write down where they stop:

- See what you did wrong in your last games on Lichess
- Do what is due today
- Play a game, and find out where you lost it

**The statistics,** in the four weeks before and after a version. `app_version` tells them apart, and no new events are
needed:

| Step | Event | Should go up |
| --- | --- | --- |
| 1 | `games:player_claim` | for each `games:source_add` |
| 2 | `training:exercise_finish` | in each visit |
| 2 | `app:visit_start` with `days_of_use` of 1 and more | in all |
| 5 | `training:exercise_finish` with the kind `puzzle` | in each visit |
| 7 | `training:exercise_finish` with the kind `own_puzzle` | in all |

With few users, a difference may be chance. What people do in front of us counts for more.

## What stays as it is

- The coach that pauses at a blunder, and the answers to "Why?"
- Empty pages that say why they are empty, and have a button
- "Undo" after something was removed, instead of a question before it
- Downloads only when they are needed, with their size
- Buttons with names during a game
- The layout of an upright tablet

## What needs a decision

1. **What a hint costs (step 5).** *Recommendation:* the rating stays as it is, and the puzzle does not count as solved.
   The rating is there to find puzzles of the right difficulty, and a hint says little about that. Half of the points
   would be the alternative, and is harder to explain.
2. **Training puzzles that nobody has looked at (step 7).** Version 1.3.0 asks first, on purpose.
   *Recommendation:* yes, if the check of 50 puzzles goes well. Leaving one out after trying it is less work than
   deciding about all of them.
3. **Names in the bar (step 8).** Version 0.7.0 took them away. *Recommendation:* yes, from a height of 700 on.
   And "Games" for the page as well, because people look for their games, with the sign `list_alt`.
4. **The verdict on every tab (step 10).** Version 1.3.5 moved it into the list of moves. *Recommendation:* yes, as one
   line.
5. **The rail (step 12).** Narrow everywhere, or only beside a board? *Recommendation:* everywhere. Otherwise the
   buttons move whenever a board opens. Desktops lose the name next to the logo.
6. **When.** *Recommendation:* step 0 now, as 1.11.2. Steps 1 to 6 as a version of their own before Release 26, because
   they help more people than anything that is planned after them. Then 8 to 12 and 14, and 13 by itself. Step 7
   follows its check, and step 15 fits in anywhere.
