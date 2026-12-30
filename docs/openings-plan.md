# Plan: openings, endgames, and what else En Croissant has

[En Croissant](https://encroissant.org) 0.16.2 compared with RookLab including Release 22, on 30 December 2026. It
is a desktop program for databases and preparing openings. This plan takes over what fits a trainer that also runs on
phones. RookLab writes its own code, texts and pictures.

Turning a picture into a position is left out, as decided. So are FIDE profiles, tools for cleaning up databases, logs
of the engine, boards in 3D and forced en passant.

## Order

| Release | What | Size | Needs a decision |
| --- | --- | --- | --- |
| 24. Your openings (done, version 1.10.0) | What a player plays, finding a position, rating history, one opponent with two accounts | large | |
| 25. Your repertoire (done, version 1.11.0) | Building it, seeing the gaps, training it | large | |
| 26. Endgames and better reports | Results for up to 7 pieces, brilliant moves, accuracy by phase | medium | yes |
| 27. More engines and boards | Engines side by side, playing against your own, tabs on desktops | large | |
| 28. Languages | RookLab in more than English | medium | yes |
| 29. Reference games | Tournament games to download and search | very large | yes |

Release 24 comes first because its index of positions is used again in 25 and 29. Release 29 is last because it
costs the most and helps the fewest people. Any release but 25 can be moved without breaking the others, and 27 can
be split. Electronic boards (Release 23) are not affected.

Every release is finished as [ROADMAP.md](../ROADMAP.md) says. New pages join `test/support/every_screen.dart`. Every
table that is not derived from others joins the backup, with a test that merges two devices.

## Release 24: Your openings

**What you get**

- **What a player plays:** a page for you, or for any player you have added. For each position it shows the moves they
  chose, how often, and how those games ended, as White or as Black. Next to it is what others play there
- The same filters as on the page of a player: side, speed, period
- **Find this position:** from any board, all games in your library that reached it, by any order of moves
- **Rating history** of a player, as a chart for each speed
- **One opponent, two accounts:** Lichess and Chess.com together. For your own games this exists: "Your games" already
  has those of all accounts that are yours

**Steps**

1. *The index.* A new file, `positions.db`, next to the database. For each position of a game it has a number made
   from the first four fields of the FEN, the game, the half-move and the move played. `OpeningBook` compares
   positions in the same way. The file follows from the games, so it stays out of the backup, and the app makes it
   again if it is missing or damaged.
2. *Filling it.* In another isolate, in the background, after the start and after an import. A deleted game goes from
   the index too.
3. *More games of a player.* A page of games is 50 today. "Load more for openings" gets up to 500 in one go, can be
   stopped, and says how many there are. Those go into the index only, and not into the library, which would fill up
   with games that nobody chose. The index keeps just the moves of the opening, the result, the rating and the link.
4. *The page.* It takes the board and the table of moves from the explorer (`book_moves.dart`). A tap on a number of
   games lists them. "Learn this line" is there as in the explorer.
5. *Find this position*, in the menu of the board, the report and the explorer.
6. *Rating history.* The games have the ratings already (`WhiteElo`, `BlackElo`), so the chart works offline.
   Lichess also has the whole history in one answer (`/api/user/{name}/rating-history`). Chess.com only gives the
   latest and the best rating, so there the chart begins with the oldest game that is loaded, and says so.
7. *Two accounts.* A table `people`, and a new kind of `GameGroup` next to `GamesOfPlayer`. Joining and separating
   change no game.

**Measured** on 10,000 tournament games of 82 half-moves on average, on a PC

| Index | Size for each game | All moves from the first position, over 9,453 games |
| --- | --- | --- |
| First 24 half-moves | 0.6 KB | 4.5 ms |
| First 40 half-moves | 1.0 KB | 4.5 ms |
| Whole game | 2.2 KB | 4.5 ms |

Reading a game and working out its positions took 1.2 ms. So 5,000 games need about 6 seconds and 11 MB for whole
games. The library gets whole games, and the extra games of players the first 40 half-moves. The filters were not
part of the measurement, and a phone still has to be measured.

**Tests:** the same position by two orders of moves; en passant and castling rights that differ; Chess960 and games
from a set-up position; an index that is missing, damaged or half full; games deleted, imported twice or restored from
a backup; a player with no games; loading that is stopped or fails halfway.

**Watch out**

- "You score 40% here" means little after three games. Few games get a note, not a colour.
- Lichess sends about twenty games in a second, so 500 take about 25 seconds.

## Release 25: Your repertoire

**What you get**

- One or more repertoires, each for White or Black, with any variations
- **Build:** for each position, the likely replies of the opponent, how often they come, and which you have an answer
  to. "Next gap" and "biggest gap" lead to what is missing
- **How much is covered,** in per cent, for the whole repertoire and for each reply
- **Train:** single positions that come back after 1, 3, 7 and 21 days, as the openings do now, or everything from the
  first move
- Starting from what you play already (Release 24), from the explorer, or from a PGN file. Saving as PGN
- After a game: where you, or your opponent, left your repertoire

**Steps**

1. *A larger book.* The one in the app has 9,192 positions, from one month of games in 2015, up to 24 half-moves deep.
   That is enough for main lines, but not for judging gaps. `tool/build_openings.dart` makes a larger one from newer
   months, as a download like the large collections of puzzles. The games of Lichess are free to use (CC0). First
   find out how many months are needed, and how large the file gets.
2. *Storing it.* A table `repertoires` with the name, the side, the position where it begins, and the moves as PGN.
   `Game` can hold variations already.
3. *Working out the coverage.* A pure class without any widgets. Only the opponent's moves have a probability; at
   your own moves it stays the same. A line is covered when its position has fewer games in the book than a limit that
   you can change. The biggest gap is the likeliest position without an answer. A position reached in two ways counts
   as one.
4. *Build,* with the table of moves from Release 24.
5. *Train.* A new `TrainingKind` for one position in a repertoire, with the same table and the same intervals. What
   you know stays known when you add a variation, because it hangs on the position.
6. *The openings you learn now* stay as they are. "Make a repertoire of these" is offered, never done by itself.
7. *Your games,* compared with the repertoire in the report on a game.

**Tests:** coverage worked out by hand for small trees; transpositions, also in circles; two answers of your own in
one position; removing a move that you were training; importing files with errors; the backup from both sides.

**Watch out**

- En Croissant asks after each move how hard it was, from 1 to 4. RookLab knows from the moves themselves, as it does
  everywhere else, and should not start asking.
- This is the page with the most on it. It has to work on a phone first.

## Release 26: Endgames and better reports

**What you get**

- **Won, lost or drawn,** for sure, in every position with up to 7 pieces, and which moves keep it that way. No files
  are needed, and it works on phones
- **Brilliant moves** in reports: a sacrifice that is the only good move
- **Accuracy in the opening, the middlegame and the endgame,** for both sides
- **Where the game left the book,** and who left it

**Steps**

1. *Endgames.* The [Lichess tablebase](https://github.com/lichess-org/lila-tablebase) answers without an account.
   I tried it: the answer has the result, and that of each move. A button "Look it up" on the board, and a setting to
   do it always. `lib/online` does the asking, and answers are remembered. The files that you can choose on Windows
   and Linux since Release 22 stay, and are asked first.
2. *Words* for "won, but the 50-move rule makes it a draw", which is one of the possible answers.
3. *Phases.* The three phases as Lichess divides a game, by the pieces that are left. `GamePart` in the insights
   counts moves instead, and stays as it is, because its numbers can be compared between games.
4. *Brilliant moves.* "The only good move" needs the second-best move too, but reports ask the engine for one line.
   So this is part of deep reports only. First measure how much longer they take. The analysis gets version 3, and
   versions 1 and 2 stay readable. The rules for losing a piece are in `lib/marks`, and have to move to `lib/chess`
   if the reports are to use them.
5. *Leaving the book,* with the opening book that is there.

**Tests:** all kinds of answers, also none and nonsense; no question without the user wanting it; a list of famous
sacrifices, and of moves that only look like one; old analyses; games without an endgame.

**Watch out:** if every second game has a brilliant move, the word is worth nothing. Try the rule on a thousand games
before it goes in.

## Release 27: More engines and boards

**What you get,** on Windows and Linux, and tabs on a Mac too

- Several engines of your own, and up to three that look at the position side by side
- Playing against an engine of your own, or letting it play a bot
- Several boards open at once, in tabs

**Steps**

1. *A list of engines* instead of one. The setting from Release 22 becomes the first in the list. It stays out of the
   backup, as it does now.
2. *Side by side.* `boardEngineProvider` gives one engine today. The panel gets one block for each, and the threads
   and the memory are divided between them.
3. *As an opponent.* A new kind of `Opponent`, with a time or a depth for each move. The rules for engines that hang,
   crash or play an illegal move are there already. The saved game stores it so that another computer can say what is
   missing.
4. *Tabs,* as a pull request of its own. `BoardController` is there once today, and becomes one for each tab, with
   undo, the engine and the saved board. Only the tab that is visible lets the engine think.

**Tests:** two engines, one of which crashes; removing an engine during a game; closing a tab with changes; the app
closed with several tabs and opened again; that the name of an engine never reaches the statistics.

**Watch out**

- Phones cannot start other programs, so nothing changes there.
- Tabs are the largest change to existing code in this plan, and need the most testing for what they give. If one
  thing here is to be left out, I would leave out tabs.

## Release 28: Languages

**What you get:** RookLab in the language of your device, or in one that you choose.

**Steps**

1. *Getting ready.* The app has about 1,150 texts with 9,600 words, all in one file, so nothing has to be collected.
   Look for sentences that are put together from parts, above all in the explanations of moves. They cannot be
   translated like that.
2. *A choice of language* in the settings, and dates and numbers that follow it.
3. *A made-up language* with longer words, for the tests that look at every page at every size. It finds buttons that
   are too small before anybody translates.
4. *The first languages.* I can write a first version. Somebody who speaks the language and plays chess has to read
   it, because the terms are easy to get wrong.
5. *Help from others:* how to add a language in [CONTRIBUTING.md](../CONTRIBUTING.md), and a test that finds missing
   texts and wrong placeholders. What is not translated is shown in English.

**Tests:** all pages in the made-up language; plurals in a language with more than two forms; what screen readers say.

**Watch out**

- Each release after this one has to be translated too. That is why it comes after the releases with the most text.
- Languages that are written from right to left need more: everything but the board has to be mirrored. Not at first.
- The website, the page on Google Play and the free books stay in English.

## Release 29: Reference games

**What you get**

- A collection of tournament games to download, on any device that has room for it
- Searching by player, event, year, rating, result and opening
- Finding a position in all of them, and what strong players do there, next to your own games
- Searching by material, such as rook and pawn against rook
- In reports, the first move that nobody in the collection has played
- Collections of your own from any PGN file, however large

**Steps**

1. *Measure first.* Try the format with the whole collection on a cheap phone before anything else is built. Go on
   only if it is fast and small enough there.
2. *The collection.* [Lichess broadcasts](https://database.lichess.org/#broadcasts) has 1,335,880 tournament games.
   `tool/` makes a file from them, which becomes a release on GitHub like the puzzles and the books.
3. *The format.* A file of its own for each collection, never the database with your games. Two bytes for a move make
   about 220 MB, and names and events come on top. The index from Release 24 would add about 800 MB even for the
   first 24 half-moves. So the file only stores how often each move was played in positions with several games, and
   rarer positions are found by going through the games.
4. *Searching,* in another isolate, with first results at once and a way to stop.
5. *The page,* and "What strong players do" in Releases 24 and 25.
6. *Importing large files* in pieces, without holding them in memory.

**Tests:** results compared with a slow and simple search; files that are damaged or too large for the device; stopping
and going on with a download; memory during an import.

**Licences,** as their pages say today

| Collection | Licence | So |
| --- | --- | --- |
| Lichess broadcasts, 1.3 million | CC BY-SA 4.0 | We may offer it, with credit and under the same licence |
| Lichess games of all players | CC0 | Free, but these are not tournament games |
| [Lumbra's Gigabase](https://lumbrasgigabase.com), more than 10 million | CC BY-NC 4.0 | We do not offer it. You can import it yourself |

**Watch out:** the broadcasts are mostly from recent years. Classic games are missing, and the page should say so.

## What needs a decision

1. **Looking up endgames (Release 26).** The position would go to a server of Lichess that the app does not ask
   today. No name goes with it, but the server sees the internet address, as with every request. The answers about
   data safety on Google Play and the sentence about going online in the README have to be checked and changed.
   *Recommendation:* yes, with a button, and off until you ask for it.
2. **Which languages first (Release 28),** and who reads them. *Recommendation:* one or two that you or people you
   know speak. A bad translation is worse than none.
3. **Whether reference games are worth it (Release 29).** *Recommendation:* decide after Release 25. With the larger
   book from there, most people will not miss them. If somebody only wants to know what masters play, Lichess has a
   service for that, which answers without an account today. That would be much less work, but it needs the internet,
   and the same decision as the endgames.

None of the six needs a new permission. I expect no new package before Release 29.
