# UX review of 1.12.0: put the reason first

Written on 31 December 2026. No code changes with it. [ux-plan.md](ux-plan.md) is the review before, done in 1.12.0.

1.12.0 made features easy to find. What is left is order. On the pages people open most, the reason they came sits below
the controls that set the page up, or is not there at all.

Based on 1,365 rendered screens of 1.12.0 in six sizes, first-run and returning-user passes, and the code. Nobody was
watched using it, and no real device was used. The sketches use sample data. Sizes are in logical pixels.

## 1. Your own games get a page of their own

A new user is greeted with "Nothing to repeat today". The best thing RookLab does, learning from your own games, is
spread over three entries, the fourth to sixth, and each of them opens an empty page.

| Now | Sketch: the first start | Sketch: the page, at first |
|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/1-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/1-first-start-sketch.webp" width="260" alt="Sketch: the first start"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/1-page-at-first-sketch.webp" width="260" alt="Sketch: the page, at first"> |

1. One card on the first page, with one button. It leads to the page "Learn from your own games".
2. Four more ways in. Only the game needs a download first. Everything else appears after the first visit, when it means
   something.
3. The name goes in here, on the page itself. No dialog, no "Mine or somebody else's": on this page it is always yours.
4. The page says what it will be, instead of being empty.

## 2. The first page says what to do today

"Work on this first" is the best advice in the app, but it is on another page, behind the sixth entry. Your last game is
not mentioned at all. Nine entries come in three different styles, so none stands out.

| Now | Sketch: the first page | Sketch: the page, later |
|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/2-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/2-first-page-sketch.webp" width="260" alt="Sketch: the first page"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/2-page-later-sketch.webp" width="260" alt="Sketch: the page, later"> |

1. What is due stays first, with the board you will see. Tapping the days in a row leads to Progress, as now.
2. All about your own games is behind one card. It says what is new there: the last game, what there is to solve, and
   what to work on.
3. One style for everything else, and all of it fits on the screen. Now the openings need a scroll.
4. The page begins with what comes back. This "Start" is only about your mistakes, the one on the first page about
   everything.
5. Your last game, one tap from its report. If it is not analysed yet, the button does that and opens it.
6. The first finding from "What your games say", with the button it has there. The two pages below stay as they are.

Sketch for a desktop, the first page:

<img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/2-first-page-desktop-sketch.webp" width="820" alt="Sketch, desktop: the first page">

Sketch for a desktop, "Learn from your own games":

<img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/2-page-desktop-sketch.webp" width="820" alt="Sketch, desktop: Learn from your own games">

## 3. A player's page starts with the games

On a phone the first game starts 758 px down a 915 px screen, under eleven buttons and a search field. On a small phone
it is not on the screen at all. In "What your games say", three rows of buttons and filters come before the advice.

| Now | Sketch: Games |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/3-games-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/3-games-sketch.webp" width="260" alt="Sketch: Games"> |

1. Four tabs replace two buttons and a separate page. They are the same for you and for anybody else.
2. One filter button instead of four menus. It shows how many are set.
3. Analysing the latest games is one button. Choosing single ones moves to the menu, so the checkboxes go.
4. Each game says only what differs: the opponent, how it ended, and what the analysis found.

| Now | Sketch: Insights |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/3-insights-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/3-insights-sketch.webp" width="260" alt="Sketch: Insights"> |

1. The advice is the first thing on the page. Its sentence "Look up its usual moves in the training for openings" goes,
   because the button does that.
2. Plain titles. "You do not win won games" has to be read twice.
3. Mistakes and Over time follow on the same page, so there are no tabs inside tabs. The numbers and the filter come
   after the advice.

## 4. Exercises keep the question, the board and the button together

On a desktop, "Hint" is 746 px below the question it belongs to. On a phone it sits between the board and the question,
with a third of the screen empty below. After the answer to a mistake, the only button is "Next", although the report
has a tab "Why?" for the same move.

| Now | Sketch: the question | Sketch: the answer |
|---|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/4-exercise-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/4-question-sketch.webp" width="260" alt="Sketch: the question"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/4-answer-sketch.webp" width="260" alt="Sketch: the answer"> |

| Now, desktop panel | Sketch, desktop panel |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/4-desktop-now.webp" width="260" alt="Now, desktop panel"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/4-desktop-sketch.webp" width="260" alt="Sketch, desktop panel"> |

1. The question is right below the board, on every size.
2. The button is where the thumb is, as wide as it can be. It still turns into "Show the answer". The bar with the five
   destinations gives way, as it does on tablets. In a test build that made the board 360 instead of 332 wide for
   puzzles on a small phone, and 348 instead of 292 for openings.
3. The answers from the report's "Why?" are shown here, where the mistake is being repaired, with the way to the whole
   game.
4. On a desktop the button follows the question. The space below shows how far you are.

## 5. Progress leads to practice

"Your puzzles by theme" knows what you are bad at, but its rows cannot be tapped. It also puts a theme with 0 of 2 above
one with 13 of 20, so chance decides the order.

| Now | Sketch |
|---|---|
| <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/5-progress-now.webp" width="260" alt="Now"> | <img src="https://raw.githubusercontent.com/Mansour-J/RookLab/91455d8a13ae8e9cbb5b230aca83404da557e957/5-progress-sketch.webp" width="260" alt="Sketch"> |

1. Dates below the chart, as the page with ratings has. The line "The oldest is on the left" goes.
2. The three weakest themes with at least five tries, each with a button. All themes are one tap further.
3. The repertoire is counted too. Now it is missing from this list.

## Wrong now, small to fix

- **Page titles are 14 px instead of 22.** `theme.dart` takes `titleLarge` before Flutter gives it a size, so every
  title falls back to the default and is smaller than the 16 px headings below it. Setting the size there fixes it: of
  16 pages tried on two phones, only "Puzzles from your analysed games" gets cut off and needs a shorter name.
- **The first puzzle can cost 64 points.** The first ten use a large step on purpose. Say so, and show the rating after
  them.
- **One empty page has another way out.** "Your mistakes" and "What your games say" let you add yourself. "Puzzles from
  your analysed games" only leads to Games.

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

## Leave as it is

The coach that pauses at a blunder, the one-line verdict in the report, the settings with an index, and downloads that
ask first. The report's first screen on a phone is the best page in the app.

## Order, and what you need to decide

- **Order:** the small fixes, then 4, 3, 1 with 2, and 5. Part 4 touches one layout that every exercise shares. Part 3
  has to come before 1 and 2, because their cards lead there.
- **Is the first tab still "Training"?** I recommend "Today", because that is what the page is about.
- **May RookLab look for your new games when you open "Learn from your own games"?** The last game is only current if it
  does. The privacy policy says it asks a site when you open or refresh a player, so it would need half a sentence more.
  I recommend yes.
- **May the bottom bar disappear during exercises on phones?** I recommend yes. The × and the back gesture stay.
