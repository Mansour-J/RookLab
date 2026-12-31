# UX review of 1.14.0: put the reason first

Written on 31 December 2026. The only code that changes with it is the board of sets on tablets.
[ux-plan.md](ux-plan.md) is the review before, done in 1.12.0.

The new sets are thorough, and their pages say what to do next. What is missing is the way there and back: "Start" does
not know the new puzzles, and the first page has grown by two entries. What the review of 1.12.0 found is all still so.

Based on 1,611 rendered screens of 1.14.0 in six sizes, passes through the new pages with made-up sets, a first start
and a return, and the code. Nobody was watched using it, and no real device was used. The sketches use sample data.
Sizes are in logical pixels.

## 1. Your own games get a page of their own

A new user is greeted with "Nothing to repeat today". The best thing RookLab does, learning from your own games, is
spread over three entries, the sixth to eighth, and each of them opens an empty page. They are lower now: "Your
mistakes" was at 615 px in 1.12.0, and is at 775. For a returning user, "Work on this first", the best advice in the
app, is behind the eighth entry, and the last game is not mentioned at all.

| Now | Sketch: the first start | Sketch: the page, at first |
|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/1-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/1-first-start-sketch.webp" width="260" alt="Sketch: the first start"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/1-page-at-first-sketch.webp" width="260" alt="Sketch: the page, at first"> |

1. One row among the others, which leads to the page "Learn from your own games". Nothing else about your games is on
   the first page, now or later.
2. The name goes in here, on the page itself. No dialog, no "Mine or somebody else's": on this page it is always yours.
3. The page says what it will be, instead of being empty.

| Sketch: the page, later |
|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/1-page-later-sketch.webp" width="260" alt="Sketch: the page, later"> |

1. Your mistakes, with a "Start" of their own. They are no longer part of "Start" on the first page.
2. Your last game, one tap from its report. If it is not analysed yet, the button does that and opens it.
3. The first finding from "What your games say", with the button it has there.
4. Everything else about your games. The openings that you played and your ratings are on the page "What your games say"
   now.

Sketch for a desktop, "Learn from your own games":

<img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/1-page-desktop-sketch.webp" width="820" alt="Sketch, desktop: Learn from your own games">

## 2. The first page is short, and the same every day

With the two new ones there are eleven entries in three styles, on 1,235 px, so none stands out, and the openings are no
longer on the first screen of a phone. Three of the entries are about your own games, and "Start" mixes the mistakes
from those with everything else.

| Now | Sketch: the first page |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/2-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/2-first-page-sketch.webp" width="260" alt="Sketch: the first page"> |

1. What is due stays first, with the board you will see: puzzles from your sets, openings, your repertoire and traps.
   The mistakes from your games are repeated on their own page. New puzzles could follow (part 6).
2. Your own games are one row, in the style of all the others. Like them, it says in small letters if something is
   waiting.
3. One style for everything else, and all of it fits on the screen, with Progress as one of them. "Puzzle sets" is both
   Woodpecker and spaced repetition (part 7).

Sketch for a desktop, the first page:

<img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/2-first-page-desktop-sketch.webp" width="820" alt="Sketch, desktop: the first page">

## 3. A player's page starts with the games

On a phone the first game starts 758 px down a 915 px screen, under eleven buttons and a search field. On a small phone
it is not on the screen at all. In "What your games say", three rows of buttons and filters come before the advice.

| Now | Sketch: Games |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/3-games-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/3-games-sketch.webp" width="260" alt="Sketch: Games"> |

1. Four tabs replace two buttons and a separate page. They are the same for you and for anybody else.
2. One filter button instead of four menus. It shows how many are set.
3. Analysing the latest games is one button. Choosing single ones moves to the menu, so the checkboxes go.
4. Each game says only what differs: the opponent, how it ended, and what the analysis found.

| Now | Sketch: Insights |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/3-insights-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/3-insights-sketch.webp" width="260" alt="Sketch: Insights"> |

1. The advice is the first thing on the page. Its sentence "Look up its usual moves in the training for openings" goes,
   because the button does that.
2. Plain titles. "You do not win won games" has to be read twice.
3. Mistakes and Over time follow on the same page, so there are no tabs inside tabs. The numbers and the filter come
   after the advice.

## 4. Exercises keep the question, the board and the button together

This is also so in Woodpecker and spaced repetition. On a desktop, "Hint" is 746 px below the question it belongs to. On
a phone it sits between the board and the question, with a third of the screen empty below. After the answer to a
mistake, the only button is "Next", although the report has a tab "Why?" for the same move.

| Now | Sketch: the question | Sketch: the answer |
|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/4-exercise-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/4-question-sketch.webp" width="260" alt="Sketch: the question"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/4-answer-sketch.webp" width="260" alt="Sketch: the answer"> |

| Now, desktop panel | Sketch, desktop panel |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/4-desktop-now.webp" width="260" alt="Now, desktop panel"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/4-desktop-sketch.webp" width="260" alt="Sketch, desktop panel"> |

1. The question is right below the board, on every size.
2. The button is where the thumb is, as wide as it can be. It still turns into "Show the answer". The bar with the five
   destinations gives way, as it does for puzzles on tablets. In a test build that made the board 360 instead of 332
   wide for puzzles on a small phone, and 348 instead of 292 for openings.
3. The answers from the report's "Why?" are shown here, where the mistake is being repaired, with the way to the whole
   game.
4. On a desktop the button follows the question. The space below shows how far you are.

## 5. Progress leads to practice

"Your puzzles by theme" knows what you are bad at, but its rows cannot be tapped. It also puts a theme with 0 of 2 above
one with 13 of 20, so chance decides the order. Your sets are not there at all: after 36 puzzles from sets in one day,
it says "Puzzles solved: 0 of 0".

| Now | Sketch |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/5-progress-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/5-progress-sketch.webp" width="260" alt="Sketch"> |

1. Dates below the chart, as the page with ratings has. The line "The oldest is on the left" goes.
2. The three weakest themes with at least five tries, each with a button. All themes are one tap further.
3. The repertoire and the sets are counted too. Now they are missing from this list. Your mistakes, and how accurate you
   play, move to the page about your own games.

## 6. "Start" leads on to the new puzzles

"Start" repeats what is due from your sets, but never begins a new puzzle, and does not mention a Woodpecker cycle that
is open. In the test, everything due was done, and the page said "Nothing to repeat today. Well done!" with 81 new
puzzles ready and a cycle at 24 of 60. Only the entries further down say so. Whoever only uses "Start" never gets past
the puzzles they began in the set.

| Now, at the end of "Start" | Sketch |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/6-end-now.webp" width="260" alt="Now, at the end of Start"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/6-end-sketch.webp" width="260" alt="Sketch"> |

1. The end offers what is waiting, the new puzzles before the open cycle. There are as many new ones as the set itself
   would give, 20 in one go with the 12 that were due, so nobody learns more than their plan says.
2. "Enough for today" is always there. The first page says beforehand that new ones could follow (part 2).

## 7. One place for sets, and a new one in two taps

Woodpecker and spaced repetition are two entries, with two lists and two pages that are both called "Create a set".
Those two look the same: above the plan, which begins 950 px down on a phone, below the downloads, only the hint about
the size differs. The whole page is 1,380 to 1,490 px long, although every choice on it already has a good answer.

| Now: a new set for Woodpecker | Now: for spaced repetition |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/7-woodpecker-now.webp" width="260" alt="Now: a new set for Woodpecker"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/7-spaced-now.webp" width="260" alt="Now: for spaced repetition"> |

| Sketch: all sets | Sketch: a new set |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/7-sets-sketch.webp" width="260" alt="Sketch: all sets"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/7-new-set-sketch.webp" width="260" alt="Sketch: a new set"> |

1. One list, with the method in each row, and what to do next as a button.
2. The first question is what you want, with the name of the method below it. This is where somebody needs help to
   choose, not on the first page.
3. The answers are filled in, so "Create and start" can be the second tap. Themes, difficulty and size open one at a
   time. The rest is folded.
4. "About 8 a day" is what people can decide. Now it is the explanation of "Learned at the same time: 50 puzzles".

## 8. The page of a set: first what you can act on

These pages begin with what to do next, which is right. But on a phone they are 1,950 to 2,060 px long, and the part
with something to do, "Keep slipping" or "Not getting better yet", comes after the calendar and the charts, up to 1,470
px down.

| Now | Sketch |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/8-set-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/8-set-sketch.webp" width="260" alt="Sketch"> |

1. As many new ones as belong to today, not all 34 that are ready. The number should not look like a debt.
2. What keeps slipping comes right after, and only if there is something. Now the part also stands there to say "There
   are none".
3. The numbers behind it are one line each, and open their charts. The same order works for Woodpecker, with "Not
   getting better yet" in second place.

## 9. A hint says what it costs

"Hint" is the same button everywhere, but not the same thing. In the other puzzles it leaves your rating alone. In a
set, one tap counts the puzzle as missed. The page says so before the first puzzle only, and in "Start" not at all.
Right after the tap it says when the puzzle comes back, but not why.

| Now, after "Hint" | Sketch: the question | Sketch: after the hint |
|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/9-hint-now.webp" width="260" alt="Now, after Hint"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/9-question-sketch.webp" width="260" alt="Sketch: the question"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/9-hint-sketch.webp" width="260" alt="Sketch: after the hint"> |

1. What it costs stands on the button, before somebody taps it.
2. And after it, why the puzzle comes back. What comes once more is counted apart, so "1 of 20" does not turn into "1 of
   21".

## 10. The same on tablets, small phones and sideways

Nothing above is only for one size. The pages have the same parts in the same order everywhere. What changes is how many
of them stand side by side, and where the button is.

| Tablet: the first page | Tablet: your own games |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-first-page.webp" width="400" alt="Tablet: the first page"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-own-games.webp" width="400" alt="Tablet: your own games"> |

| Tablet: a player | Tablet: an exercise |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-player.webp" width="400" alt="Tablet: a player"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-exercise.webp" width="400" alt="Tablet: an exercise"> |

- **Now,** "Hint" is between the board and the question here too, with the rest of the screen empty below. The first
  game of a player starts at about 650 px, and the numbers in Progress are more than 600 px away from their names.
- **One column, with room.** The board that comes next is big enough to think about, and what belongs together stands
  side by side.
- **In an exercise** the board takes the whole width, and the question and one wide button follow it.

<details>
<summary>Tablet: seven more pages</summary>

| Tablet: what your games say | Tablet: all sets |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-insights.webp" width="400" alt="Tablet: what your games say"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sets.webp" width="400" alt="Tablet: all sets"> |

| Tablet: a new set | Tablet: a set |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-new-set.webp" width="400" alt="Tablet: a new set"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-set.webp" width="400" alt="Tablet: a set"> |

| Tablet: progress | Tablet: the end of "Start" |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-progress.webp" width="400" alt="Tablet: progress"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-end.webp" width="400" alt="Tablet: the end of Start"> |

| Tablet: a hint, and what it costs |
|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-hint.webp" width="400" alt="Tablet: a hint, and what it costs"> |

</details>

| Tablet, sideways: the first page | Tablet, sideways: your own games |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-first-page.webp" width="400" alt="Tablet, sideways: the first page"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-own-games.webp" width="400" alt="Tablet, sideways: your own games"> |

| Tablet, sideways: a player | Tablet, sideways: an exercise |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-player.webp" width="400" alt="Tablet, sideways: a player"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-exercise.webp" width="400" alt="Tablet, sideways: an exercise"> |

- **Now,** "Hint" is 660 px below the question. The numbers in Progress are about 1,000 px away from their names, and
  the first page has three columns of very different length.
- **Two columns:** on the left what to do next, on the right the rest. The list of players stays beside the games, as
  now.
- **In an exercise** the button follows the question, as on a desktop, and the space below shows how far you are.

<details>
<summary>Tablet, sideways: seven more pages</summary>

| Tablet, sideways: what your games say | Tablet, sideways: all sets |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-insights.webp" width="400" alt="Tablet, sideways: what your games say"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-sets.webp" width="400" alt="Tablet, sideways: all sets"> |

| Tablet, sideways: a new set | Tablet, sideways: a set |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-new-set.webp" width="400" alt="Tablet, sideways: a new set"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-set.webp" width="400" alt="Tablet, sideways: a set"> |

| Tablet, sideways: progress | Tablet, sideways: the end of "Start" |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-progress.webp" width="400" alt="Tablet, sideways: progress"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-end.webp" width="400" alt="Tablet, sideways: the end of Start"> |

| Tablet, sideways: a hint, and what it costs |
|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-tablet-sideways-hint.webp" width="400" alt="Tablet, sideways: a hint, and what it costs"> |

</details>

| Phone, sideways: the first page | Phone, sideways: your own games |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-first-page.webp" width="400" alt="Phone, sideways: the first page"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-own-games.webp" width="400" alt="Phone, sideways: your own games"> |

| Phone, sideways: a player | Phone, sideways: an exercise |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-player.webp" width="400" alt="Phone, sideways: a player"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-exercise.webp" width="400" alt="Phone, sideways: an exercise"> |

- **Now,** one column is used on a screen that is only 412 px high. The first page is 1,290 px long, a player's page
  shows no game at all, and in "What your games say" the button of the advice is below the screen.
- **Two columns here too,** so that the first page fits without scrolling, and the games stand beside the filter.
- **In an exercise** the bar at the side stays. The height limits the board, so it would not get larger.

<details>
<summary>Phone, sideways: seven more pages</summary>

| Phone, sideways: what your games say | Phone, sideways: all sets |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-insights.webp" width="400" alt="Phone, sideways: what your games say"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-sets.webp" width="400" alt="Phone, sideways: all sets"> |

| Phone, sideways: a new set | Phone, sideways: a set |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-new-set.webp" width="400" alt="Phone, sideways: a new set"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-set.webp" width="400" alt="Phone, sideways: a set"> |

| Phone, sideways: progress | Phone, sideways: the end of "Start" |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-progress.webp" width="400" alt="Phone, sideways: progress"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-end.webp" width="400" alt="Phone, sideways: the end of Start"> |

| Phone, sideways: a hint, and what it costs |
|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-phone-sideways-hint.webp" width="400" alt="Phone, sideways: a hint, and what it costs"> |

</details>

| Small phone: the first page | Small phone: your own games | Small phone: a player | Small phone: an exercise |
|---|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-first-page.webp" width="200" alt="Small phone: the first page"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-own-games.webp" width="200" alt="Small phone: your own games"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-player.webp" width="200" alt="Small phone: a player"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-exercise.webp" width="200" alt="Small phone: an exercise"> |

- **Now,** the first page is 1,620 px long with 530 in sight, the first game is not on the screen, and "How many" in a
  new set turns into a list of six rows, which makes that page 1,715 px long.
- **One column.** What to do next always fits. Of the rest, a little may need a scroll.
- **In an exercise** the bar at the bottom goes, and the board is as wide as the screen. For a new set, the closed rows
  from part 7 are the answer.

<details>
<summary>Small phone: seven more pages</summary>

| Small phone: what your games say | Small phone: all sets | Small phone: a new set | Small phone: a set |
|---|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-insights.webp" width="200" alt="Small phone: what your games say"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-sets.webp" width="200" alt="Small phone: all sets"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-new-set.webp" width="200" alt="Small phone: a new set"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-set.webp" width="200" alt="Small phone: a set"> |

| Small phone: progress | Small phone: the end of "Start" | Small phone: a hint, and what it costs |
|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-progress.webp" width="200" alt="Small phone: progress"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-end.webp" width="200" alt="Small phone: the end of Start"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-small-phone-hint.webp" width="200" alt="Small phone: a hint, and what it costs"> |

</details>

## Wrong now, small to fix

- **Page titles are 14 px instead of 22.** `theme.dart` takes `titleLarge` before Flutter gives it a size, so every
  title falls back to the default and is smaller than the 16 px headings below it. Setting the size there fixes it: of
  20 pages tried on two phones, only "Puzzles from your analysed games" gets cut off and needs a shorter name.
- **The first puzzle can cost 64 points.** The first ten use a large step on purpose. Say so, and show the rating after
  them.
- **One empty page has another way out.** "Your mistakes" and "What your games say" let you add yourself. "Puzzles from
  your analysed games" only leads to Games.
- **Boards in sets were smaller on tablets.** For puzzles, the bar at the side gives way to the board. In Woodpecker and
  spaced repetition it stayed, because `hasBoardAndWayBack` in `app_shell.dart` did not list them. **Fixed with this
  review:** the board is 772 instead of 692 px wide, and 772 instead of 708 sideways.
- **Times run into each other.** In "Time for a puzzle, by cycle", six cycles leave 55 to 63 px for each on a phone, and
  "2 min 20 s" needs 70. So the end is cut off. "2:20" fits.

<img src="https://raw.githubusercontent.com/Mansour-J/RookLab/45a3e6a7c8cc1b1248ed15b0bf52db2cc06febe4/10-times.webp" width="330" alt="Times that run into each other">

## Smaller things

- "Play" does not say what it starts. "Play Maia 1100" does, also when the choices are scrolled away.
- Games are dated 2026-12-30. "Yesterday" and "30 December" are read faster.
- Opening traps is a list of 22 names. Add the opening and the idea in a line, and how many are learnt.
- The tab "Over time" also has "Pawns given away per move" and "Your openings", which are not over time.
- In the repertoire, "no answer" is small text below a bar that shows something else. It is the point of the page and
  deserves its own column.
- "Why?" misses threats that come a move later. After 6... Nf6 it says "Nothing is lost at once", but Qb3 attacks f7 and
  b7.
- On an empty board, three of the fourteen entries in the menu are greyed out. Leave them out until they work.
- The menu with themes has 13 in sight on a phone and no search. Group them: mates, tactics, endgames.
- The options of a set for spaced repetition are 15 settings on 2,790 px. Three matter to most people. Fold the others
  under "More".

## Leave as it is

The coach that pauses at a blunder, the one-line verdict in the report, the settings with an index, and downloads that
ask first. In the new pages: sets that go on where you stopped, the comparison only by puzzles that were done in both
cycles, and texts that never blame. The report's first screen on a phone is the best page in the app.

## Order, and what you need to decide

- **Order:** the small fixes and 6, then 4 with 9, 3, 1 with 2, 7 with 8, and 5. Part 6 is small, and decides whether
  people ever get past their first puzzles. Part 4 touches one layout that every exercise shares. Part 3 comes before 1,
  because that page leads there.
- **Decided:** your own games are one row on the first page, and everything about them is on their own page. So "Start"
  on the first page no longer repeats the mistakes from your games, as it does since 1.12.0. Their page has a "Start"
  for them.
- **Is the first tab still "Training"?** I recommend "Today", because that is what the page is about.
- **May RookLab look for your new games when you open "Learn from your own games"?** The last game is only current if it
  does. The privacy policy says it asks a site when you open or refresh a player, so it would need half a sentence more.
  I recommend yes.
- **May the bottom bar disappear during exercises on phones?** I recommend yes. The × and the back gesture stay.
- **Do Woodpecker and spaced repetition share one entry, "Puzzle sets"?** I recommend yes. Both names stay, on the sets
  and where you choose.
- **Does "Start" offer new puzzles?** Until now only the set does, on purpose. I recommend yes, after what is due.
