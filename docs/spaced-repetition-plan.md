# Plan: spaced repetition

Written on 31 December 2026, for Release 32, version 1.14.0.

Somebody who solves a puzzle forgets it again, quickly at first and then more and more slowly. Whoever solves it again
just before it is forgotten keeps it for longer each time. So a puzzle comes back after a few days, then after two
weeks, then after a month, and each puzzle has its own rhythm.

RookLab repeats mistakes, openings and traps already, always after 1, 3, 7 and 21 days. This is for hundreds of puzzles
at once, so it needs more: breaks that follow from how well each puzzle sits, a limit to how many are learned at the
same time, and a page that says whether it works.

It is not Woodpecker. There, a whole set comes again at once and the aim is speed. Here, each puzzle comes when it is
due and the aim is not to forget it.

## What you get

1. **"Spaced repetition" on the training page**, among the puzzles, with how many are waiting today.
2. **Create a set** from the 12,000 puzzles of the app, or from a collection that you have downloaded. Mixed, or about
   **one theme or several**. How hard, and how many. It says how many puzzles there are for that.
3. **The same choice for Woodpecker.** Until now, a set there was mixed or about a single theme.
4. **Train it**: first what is due, then new puzzles, as many as you want in one go. After each one, the page says when
   it comes back. At the end is how it went, and what comes next.
5. **What is due also counts for today.** "Start" on the training page takes these puzzles in, after the mistakes, the
   openings and the traps.
6. **The page of a set**:
   - what there is to do today, and if there is nothing, when the next ones come
   - how many puzzles are new, being learned, known and mastered, as a bar
   - the week ahead: how many come back on each day
   - how many you still knew in the last 30 days, compared with what you aim for, and by the length of the break
   - a calendar of the days on which you trained
   - puzzles that keep slipping, to look at them, to leave them out, or to begin them again
   - how it goes with each theme
7. **Settings for each set**, which can change at any time and count at once.

## The rules

What is remembered about a puzzle is two numbers. How many days it takes until only 9 of 10 people like you would still
know it, and how hard it is for you, from 1 to 10. Both change with each answer. All the rest follows from them.

| What | Rule | Why |
| --- | --- | --- |
| Known | Every move right at once, without a hint | As everywhere in RookLab |
| Quick, or slow | Within 10 seconds, or after more than 60. Both can be changed | Nobody has to judge themselves with buttons: the board and the clock do it |
| The first time | 3 days if it was right, 6 if it was quick, 1.5 if it was slow, half a day if it was missed | |
| Known again | The number of days grows. More for an easy puzzle, more if it was nearly forgotten, less the longer it is already | That is how memory works, and what FSRS, a public model of it, has measured with many learners |
| Missed | The number of days falls to 40 per cent. The puzzle comes back once at the end, and tomorrow | One slip does not undo months, but it has to be checked soon |
| The break | As long as it takes until you would still know 85 of 100. From 80 to 92, if you want | Less means fewer repetitions and more slips |
| | With the usual settings: 5 days, 2 weeks, 5 weeks, 11 weeks, 5 months | |
| | From three days on, up to 5 per cent longer or shorter | So that puzzles learned on one day do not come back together for ever |
| Days off | On these days nothing comes back. It moves by up to three days | Not everybody trains every day |
| New ones | Only while fewer than 50 are being learned, that is, come back within three weeks | A big set takes longer, but it is not more on a day |
| | And no more on a day than fit into one training, or than there usually are on a day, together with what is due | So a day has an end |
| | On top of that, if you ask for more | |
| Slipping | 8 times forgotten. Then the page of the set names it, and leaves it out if you want | Such a puzzle costs more time than ten others |
| Time | As in Woodpecker: it runs only while you can think about the puzzle, 15 minutes at most | |
| Rating | Never changes your puzzle rating | You know these puzzles |
| Days in a row | A day with it counts | It is training |

The database keeps every answer, and nothing that can be worked out from them. So another setting counts for all puzzles
at once, two devices can put their answers together, and the statistics can never say something else than the schedule.

## Settings

| | Usual | Choice |
| --- | --- | --- |
| Puzzles being learned at the same time | 50 | 10 to 200 |
| Puzzles in one go | 20 | 5 to 100 |
| How much you want to remember | 85 % | 80 to 92 % |
| Days off | none | any but the last |
| Order of what is due | what is nearly forgotten first | mixed, easiest first |
| New puzzles | after the others | before them, in between |
| Quick, up to | 10 s | 3 to 30 s |
| Slow, from | 60 s | 30 s to 5 min |
| Too long, so it counts as missed | never | 30 s to 10 min |
| Longest break | none | 1 month to 2 years |
| Keeps slipping after | 8 times | 3 to 15 |
| and then | name it | leave it out |

When a set is created, the page asks only for the first three. The rest is for somebody who knows why.

Left out on purpose:

- **Buttons to say how hard it was.** The clock and the board know that.
- **Several right answers before a new puzzle counts as learned.** After the answer was on the board, the second time
  says nothing.
- **A mode for holidays.** Who comes back after two weeks finds as many puzzles as they want in one go, those that are
  nearly forgotten first, and no new ones before the others are done. Nothing is lost, and nothing is counted against
  them.
- **Reminders** from the system, for the same reason as in Woodpecker: RookLab sends no notifications.

## Steps

1. **Choosing by several themes** (`puzzle_file.dart`, `puzzle_source.dart`). A puzzle about two of the themes must
   neither come twice nor be twice as likely. With six million puzzles, it still has to be quick.
2. **Woodpecker with several themes.** The names stand in the column where there was one.
3. **Storing it** (`lib/storage/spaced_table.dart`), as step 13 of the database: the sets, their puzzles, and a log of
   what happened to each. All of it is part of a backup. Two devices put their logs together.
4. **The memory** (`lib/training/memory.dart`): the two numbers, how they change, and the break that follows. No
   database, no clock, so that every rule has a test.
5. **The sets** (`lib/training/spaced_repetition.dart`): what is due, what may begin, and a training from that.
6. **What there is to say about it** (`lib/training/spaced_statistics.dart`).
7. **The pages**, which share with Woodpecker what is the same: making a set, the clock, the bars.
8. **What is due today** takes the puzzles in.
9. **Usage counts**: a puzzle here is an exercise of its own kind, and the pages are an area of their own. What the
   privacy policy says covers both already.
10. **Documents**: changelog, README, website, ROADMAP, ARCHITECTURE, STATISTICS.
