# Statistics

RookLab counts what somebody does with it, if they agree. That shows which parts are useful, whether people come
back, and what does not work. This page lists everything that can be sent, and the question that it answers. The
[privacy policy](https://rooklab.mansour.co.nz/privacy.html#statistics) says the same to those who use the app.

`test/statistics/documents_test.dart` compares both with the code, so they can only change together.

## What holds for all of it

- **Only after a yes.** RookLab asks once, when somebody has got something out of it and is done with that: not at the
  start, and never in front of a game. Until they answer, nothing is counted and there is no identifier. Both answers
  are equally easy, and can be changed in the settings. Whoever switches it off also deletes the identifier, and what
  still waits to be sent. `consentWithoutAnswer` in `lib/statistics/statistics.dart` is the only place that says what
  holds before the answer.
- **Never any content:** no names, accounts, games, positions, moves, notes, searches, names of files, links,
  addresses, messages, names of devices, or identifiers for advertising. `Event` has a constructor for everything that
  can be counted, and none of them takes a text. Amounts are ranges, so that they fit many people.
- **Nobody is known.** The identifier is a random number that is made after the yes. It belongs to one device, and
  is in no backup of RookLab or Android. PostHog is told to make no profile of a person and not to look up the place.
  *Discard client IP data* in the settings of the project has to stay on, so that it does not keep the address either.
- **It disturbs nobody.** Events are sent in the background, a few at a time. If that does not work, RookLab tries
  again later and says nothing. No more than 200 wait, and none for longer than 14 days.
- **Only our releases do it.** All other builds have no key, so they neither ask nor send:
  see [below](#a-build-that-sends).
- **Not for ever.** In the free plan of PostHog, events expire after one year. It deletes them
  [some time after that](https://posthog.com/docs/data/events-retention#how-retention-works), and the privacy policy
  says so. In a paid plan they expire after two years, so then the policy has to change first.

## What every event has

| Name | Value | What it is for |
| --- | --- | --- |
| `distinct_id` | a random number | tells apart what different people do |
| `timestamp` | the time at which it happened | the order of the events, and who comes back |
| `uuid` | a number for this event | so that nothing is counted twice |
| `app_version` | such as `1.9.0` | how fast new versions spread, and which one has a problem |
| `system` | `android`, `ios`, `linux`, `macos` or `windows` | which systems matter, and which one has a problem |
| `layout` | `compact`, `medium` or `large` | how wide the window is: see `WindowSize` |
| `is_test` | `true`, or it is missing | marks what does not come from a release. The charts leave it out |
| `process_person_profile` | `false` | PostHog makes no profile of a person |
| `$geoip_disable` | `true` | PostHog does not look up the place |

Every request also says that it comes from RookLab, from which version, when it was sent, and whether that is another
attempt. PostHog keeps the first three with the events, as `$lib`, `$lib_version` and `$sent_at`.

## The questions, and the events that answer them

In PostHog, there is a dashboard with the name of each.

### Getting started

How many get from the yes to games of their own, to an analysed game, to an opened report, and to trying a mistake
again? Where do they stop, and how long does it take?

| Event | When | What it says |
| --- | --- | --- |
| `app:statistics_allow` | Somebody has agreed. This is the first event of everybody, and says how far they had come before | `asked_after`, `progress`, `days_of_use` |
| `games:source_add` | The first games of a player have come from a site, or new ones from a file | `source` |
| `games:player_claim` | "This is me" on the page of a player | `source` |
| `games:analysis_finish` | The first, tenth or hundredth game since the app was started has been analysed | `games` |
| `games:report_open` | The report on an analysed game is open | `is_own` |
| `games:practice_start` | Somebody begins to practise the mistakes of a game in its report | |

The last step is `training:exercise_finish` with the `place` `report`.

### Adoption

Which parts are used, and by what share of the people in a week? Which kinds of training, and which opponents?

| Event | When | What it says |
| --- | --- | --- |
| `app:area_use` | A part of the app is used for the first time in a visit | `area` |

The opponents are in `play:game_start`, and the kinds of training in `training:exercise_finish`.

### Engagement

How long are the visits? How many exercises do people do, and how many do they solve, by kind and level? Whom do they
play against, and with what result?

| Event | When | What it says |
| --- | --- | --- |
| `app:visit_start` | Somebody opens the app, or comes back to it after more than 30 minutes elsewhere. Right after the yes, too | |
| `app:visit_continue` | They have been in the app for so many minutes of this visit. On a computer, that is while its window is the active one | `minutes` |
| `play:game_start` | A game against the computer begins | `opponent`, `opponent_level`, `start`, `has_clock` |
| `play:game_finish` | It is over, or left for another | `opponent`, `opponent_level`, `result`, `moves` |
| `training:exercise_finish` | An exercise is over | `kind`, `is_solved`, `level`, `place` |
| `training:run_finish` | A run of Puzzle Streak or Puzzle Storm is over | `kind`, `score`, `end` |

### Retention

Who comes back after 1, 7 and 30 days, by what they had used when they were asked, and by system?

This needs no event of its own. It begins with `app:statistics_allow`, and `app:visit_start` is coming back.

### Reliability, versions and systems

What does not work, and how often? How fast do new versions spread, and which systems and sizes matter?

| Event | When | What it says |
| --- | --- | --- |
| `app:download_finish` | A download is over, or somebody did not want it | `download`, `outcome` |
| `app:action_fail` | Something did not work. The same problem counts once in a visit | `part`, `problem` |

Versions, systems and sizes are in every event.

### What version 1.8 changed

Are the things used that it brought: undo, the buttons to learn an opening, keeping and leaving out puzzles, and
feedback? The button to practise from a report is under *Getting started*.

| Event | When | What it says |
| --- | --- | --- |
| `app:item_remove` | A player, an opening or a game was removed | `item` |
| `app:change_undo` | "Undo" after that, or after a decision about a puzzle | `item` |
| `training:opening_learn` | Somebody begins to learn an opening | `way` |
| `training:puzzle_decide` | Somebody has decided about a puzzle from their own games | `decision` |
| `settings:feedback_open` | The form for feedback is open | |
| `settings:feedback_send` | Feedback was sent. Nothing that is in it | |

## What the events say

These are all the values that there are.

| Name | Values | What it is |
| --- | --- | --- |
| `area` | `board`, `engine`, `games`, `insights`, `puzzles`, `streak`, `storm`, `mistakes`, `openings`, `traps`, `own_puzzles`, `play`, `books`, `look` | A page that is open. `engine`: it has looked at a position on the board. `play`: there is a game against the computer. `look`: a colour, a board or pieces were chosen |
| `asked_after` | `board`, `engine`, `games`, `insights`, `puzzles`, `streak`, `storm`, `mistakes`, `openings`, `traps`, `own_puzzles`, `play`, `books`, `look`, `settings` | What they had used last when they were asked, or `settings` if they agreed there |
| `days_of_use` | `0`, `1-6`, `7-29`, `30+` | How many days ago the app has kept the first game, book or result |
| `decision` | `keep`, `leave_out`, `review` | `review`: they took back an earlier decision |
| `download` | `stockfish`, `maia`, `puzzles100k`, `puzzles1m`, `puzzles_all` | |
| `end` | `time_up`, `mistake`, `out_of_puzzles`, `stopped` | Why a run is over |
| `games` | `1`, `10`, `100` | How many were analysed since the app was started |
| `has_clock` | `true`, `false` | |
| `is_own` | `true`, `false` | Whether the app knows which side they played |
| `is_solved` | `true`, `false` | Whether every move was right at once, without help |
| `item` | `player`, `opening`, `game`, `own_puzzle` | A puzzle from their games is never removed, but the decision about it can be undone |
| `kind` | `puzzle`, `mistake`, `opening`, `trap`, `own_puzzle`, `streak`, `storm` | The last two are runs, the others exercises |
| `level` | `0-999`, `1000-1399`, `1400-1799`, `1800-2199`, `2200+` | The rating of a puzzle. Other exercises have none |
| `minutes` | `1`, `5`, `15`, `60` | |
| `moves` | `0-9`, `10-29`, `30-59`, `60+` | Those of both sides |
| `opponent` | `maia`, `stockfish`, `comet`, `magnet`, `spark`, `granite`, `clamp`, `frost`, `mirage`, `echo`, `turochamp`, `bernstein`, `sargon` | |
| `opponent_level` | `0-999`, `1000-1399`, `1400-1799`, `1800-2199`, `2200+`, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8` | The rating of Maia and the characters. The level of Stockfish and the programs of the past |
| `outcome` | `done`, `failed`, `cancelled`, `refused` | `refused`: they did not want it when RookLab asked |
| `part` | `download`, `engine`, `maia`, `update`, `storage`, `feedback`, `lichess`, `chess_com` | What did not work |
| `place` | `training`, `report` | Where the exercise was |
| `problem` | `no_such_player`, `not_connected`, `too_many_requests`, `site_failed`, `wrong_file`, `no_room`, `not_saved`, `odd_answer`, `other_window`, `not_replaced`, `not_started`, `broken`, `refused`, `failed` | The kinds of problems that the code tells apart, never a message. `failed` is all that is known about the others |
| `progress` | `nothing`, `games`, `analysis`, `report`, `practice` | The furthest step of *Getting started* that they had reached. `report` only if that was since the app was started |
| `result` | `won`, `lost`, `drawn`, `unfinished` | `unfinished`: they left the game for another |
| `score` | `0-4`, `5-9`, `10-19`, `20-39`, `40+` | |
| `source` | `lichess`, `chess_com`, `file` | |
| `start` | `ordinary`, `chess960`, `position` | The position that a game began with |
| `way` | `button`, `menu` | |

## What the numbers cannot tell

- They are only about those who have agreed, and these may do other things than the rest. Nobody knows how many have
  said no, or have left before they were asked.
- What somebody did before the yes is not known, except for what `app:statistics_allow` says.
- Somebody with two devices counts as two people, and so does whoever switches the statistics off and on again.
- What was done without a connection arrives later, with the right time, but not if that takes more than 14 days.

## A build that sends

```sh
flutter run --release -d linux --dart-define=POSTHOG_KEY=phc_… --dart-define=POSTHOG_TEST=true
```

- `POSTHOG_KEY` is the key of a project in PostHog. Without it there is no question, no setting, and nothing is sent.
- `POSTHOG_HOST` is where the events go, if that is not `https://us.i.posthog.com`. With a server of your own, you can
  look at them without PostHog.
- `POSTHOG_TEST=true` marks the events with `is_test`. Everything that is not a release build does so anyway.

CI gives the key to the builds of a release, from the variable `POSTHOG_KEY` of the repository. It only allows to send
events, and is in every app that we publish, so it is no secret. All the same, it must not be in the code: what others
build from it is not ours to count.

Before the first release for iOS, the backups of iPhones have to leave out `statistics.json`, as those of Android do,
and a privacy manifest has to tell Apple what is sent.

## If somebody wants theirs to be deleted

"Have it deleted" in the settings writes feedback with the random number of the device. When it arrives:

1. In PostHog, go to *Settings*, *Project*, *Danger zone*, *Deletion requests*, and ask for this, with the number:
   `SELECT uuid FROM events WHERE distinct_id = '…'`. PostHog does it within about a week, and it cannot be undone.
2. Delete the feedback too, in Netlify and in the mailbox. It is the only thing that connects the number with whoever
   has written it.

After somebody has switched the statistics off, nobody can find out which events were theirs, not even they. Then
the events stay until they expire.

## Changing something

Begin with a question. If an event that is there can answer it, do not add another. There should never be more than 25.

1. Add it to `EventKind`, `Property` and `Event` in `lib/statistics/event.dart`. A name has a category, an object, and
   a verb in the present tense, such as `app:visit_start`. Numbers become ranges, and a constructor never takes a text.
2. Count it where it happens, with `ref.read(countProvider)(Event.…)`. That does nothing if the user has not agreed.
3. Add it here and to the privacy policy, `site/privacy.html`, and change the date there. Whoever has agreed has agreed
   to what the policy says now. If the new event is of another kind, they have to be asked again.
4. Test it in `test/app/usage_test.dart`, which insists on a test for every event.

Never change a name or a value that was released. The charts look for it, and older versions go on sending it.
