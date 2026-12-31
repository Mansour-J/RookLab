# Plan: Woodpecker

Written on 31 December 2026, for Release 31, version 1.13.0.

The method has its name from *The Woodpecker Method* by Axel Smith and Hans Tikkanen (Quality Chess, 2018). Somebody
solves a set of puzzles once, however long that takes. Then they solve the same set again, and again, each time in
about half the time. In the end they no longer work out the answers but see them. RookLab takes over the method and
its name, but no puzzle and no text of the book.

The other puzzles in RookLab are never the same twice. This is the opposite, so it needs what the others do not have: a
set that stays, cycles through it, and a clock that says whether they get faster.

## What you get

1. **"Woodpecker" on the training page**, among the puzzles, with what is waiting: "Forks: cycle 2, 45 of 100".
2. **Your sets.** Without any, the page says so, explains the method in three sentences, and has a button to create one.
3. **Create a set** from the 12,000 puzzles of the app, or from a collection that you have downloaded. Mixed, or about
   one theme. How hard, and how many. It says how many puzzles there are for that.
4. **Train it**, one puzzle after the other, with a clock. Below the board is how long this puzzle took last time. You
   can stop after any puzzle, and go on there another day.
5. **The page of a set**: which cycle you are in, what to do next, and what has changed:
   - solved at once, time for each puzzle and total time, compared with the cycle before
   - how long a puzzle took in the first cycle, and how long it takes now
   - a chart of the time for each puzzle by cycle, with your goal, and one of how many you solved
   - all cycles in a list
   - puzzles that do not get better: missed the last time, or no faster than the first time. They can be looked at again
   - for a mixed set, how it goes with each theme
6. **A plan for each set**, which can change at any time: how many cycles, how much faster, how long a break, and in
   which order the puzzles come.

## The rules

| What | Rule | Why |
| --- | --- | --- |
| Solved | Every move right at once, without a hint | As everywhere in RookLab. A cycle measures what you see without help |
| Missed | The first wrong move, or a hint. It counts at that moment | Whoever closes the page after a mistake has made it all the same |
| Time | From the moment you can move until the puzzle is solved or missed | Looking at the answer is no solving |
| | The clock stands while the page is hidden, or something is in front of it | |
| | At most 15 minutes for a puzzle | Somebody who was away must not spoil the average |
| Average | The time of all puzzles that were done, solved or missed, by their number | So a cycle that was ended early can still be compared |
| Goal | A share of the average of the cycle before. Half of it unless you choose something else | That is the method. The last cycles hardly ever get there, so the page never calls that a failure |
| Break | The next cycle waits for one day unless you choose something else. You can begin earlier | Otherwise it tests what you have just read, not what has stayed |
| Order | The easiest first, the same in each cycle. Or mixed anew each time. Or first what was missed or slow | With the same order, nothing but you has changed. The others keep you from learning the order |
| Cycles | Seven unless you choose something else. After that, more are possible | |
| Rating | Never changes your puzzle rating | You know these puzzles |
| Days in a row | A day with Woodpecker counts | It is training |

Left out on purpose:

- **Milder rules**, such as one wrong move for free. RookLab knows one rule for "solved", and a second would make its
  numbers mean two things.
- **Skipping a puzzle.** "Hint" and "Show the move" lead on, and count as missed, which is what a skipped puzzle is.
- **A limit for each day.** You can stop after any puzzle, and the page says how long the rest took last time.
- **Reminders** from the system. RookLab sends no notifications, and that would need a permission.
- **Taking single puzzles out of a set.** Those that never get better are what the method is for.

## Steps

1. **Storing it** (`lib/storage/woodpecker_table.dart`), as step 12 of the database.

   | Table | What is in it |
   | --- | --- |
   | `woodpecker_sets` | name, theme, range of ratings, the plan, and whether it was deleted |
   | `woodpecker_puzzles` | the puzzles themselves, in their order |
   | `woodpecker_cycles` | when each began and ended |
   | `woodpecker_attempts` | how each puzzle went in each cycle, and how long it took |

   The set keeps a copy of its puzzles, about 150 bytes for each. So it stays the same when a download is deleted or
   replaced, and on another device after a backup. A cycle is written with its first attempt, so opening the page and
   leaving it changes nothing.

   Of a deleted set only the puzzles go. The rest stays, so that an older backup does not bring it back, and the days on
   which you trained still count.

2. **The backup** joins all four. Attempts of two devices in the same cycle are put together. The plan that was changed
   last is kept.

3. **Choosing puzzles.** `PuzzleSource` learns to count, which is as fast as choosing: a download has a list of how many
   puzzles there are for each rating and theme. `PuzzleCollections` becomes a control that says what was chosen, instead
   of changing where all other puzzles come from. Puzzles from your other sets come last.

4. **The rules** (`lib/training/woodpecker.dart`) without widgets: the order of a cycle, what to do next, the
   comparisons, and what does not get better.

5. **The pages**, in `lib/features/training`: the sets, a new set, one set, and the training. `ExerciseView` tells about
   every step, so that the clock can stop at the first wrong move.

6. **Charts.** Two with columns, one for the time and one for how many were solved, because one chart cannot have two
   scales. The goal is a dashed line across each column, since each cycle has another.

7. **Statistics.** Whether it is used, whether puzzles in it are solved, and how many cycles people finish. These are
   one part and one kind more, and a new event `training:cycle_finish`. `STATISTICS.md` and the privacy policy say so.

8. **Everything else**: the days in a row, the changelog, the features page, README, ROADMAP.

## Tests

- The database: from step 11 to 12, and a backup from before
- Two devices: the same cycle on both, a set deleted on one and trained on the other, two versions of a plan
- The rules, worked out by hand: a cycle ended early, a first cycle, a cycle without a miss, equal times
- The three orders, and that a mixed one stays the same after the app was closed
- The clock: hidden pages, a dialog in front, a wrong move, a hint, a shown move, more than 15 minutes
- Closing after a wrong move without going on: it still counts, once
- Fewer puzzles than wished for, none at all, a download that cannot be read, a download that is deleted meanwhile
- Every new page in `test/support/every_screen.dart`, in all sizes, both themes and with large text
- A set of 1,000 puzzles over seven cycles: how long the page takes to open

## Watch out

- What is on the board and what is stored are two things. If the puzzle that comes next followed from what is stored,
  the board would jump at the first wrong move.
- "50% faster" and "in 50% of the time" are not the same. The texts say "half the time" and "31% less time".
- An older version cannot open the database afterwards. The changelog has to say it.
