# Statistics

RookLab counts what somebody does with it. That shows which parts are useful, whether people come back, and what does
not work. This page lists everything that can be sent, and the question that it answers. The
[privacy policy](https://rooklab.mansour.co.nz/privacy.html#statistics) says the same to those who use the app.

`test/statistics/documents_test.dart` compares both with the code, so they can only change together.

## What holds for all of it

- **On from the first start,** without a question. The privacy policy says so, and "Count what I use" in the settings
  switches it off. That also deletes the identifier, and what still waits to be sent. `countsUseProvider` in
  `lib/statistics/statistics.dart` is the only place that says what holds until somebody chooses.
- **Never any content:** no names, accounts, games, positions, moves, notes, searches, names of files, links,
  addresses, messages, names of devices, or identifiers for advertising. `Event` has a constructor for everything that
  can be counted, and none of them takes a text. Amounts are ranges, so that they fit many people. An
  [error](#errors-and-crashes) is sent without its text, and the [log](#the-log) has only words from the code, for the
  same reason.
- **Nobody is known.** The identifier is a random number that is made at the first start. It belongs to one device, and
  is in no backup of RookLab or Android. PostHog is told to make no profile of a person and not to look up the place.
  *Discard client IP data* in the settings of the project has to stay on, so that it does not keep the address either.
- **It disturbs nobody.** Events are sent in the background, a few at a time. If there is no connection, or PostHog
  cannot take them, they wait on the device, and RookLab tries again later. No more than 200 wait, and none for longer
  than 14 days.
- **Only our releases do it.** All other builds have no key, so they count nothing: see [below](#a-build-that-sends).
- **Not for ever.** In the free plan of PostHog, events expire after one year. It deletes them
  [some time after that](https://posthog.com/docs/data/events-retention#how-retention-works), and the privacy policy
  says so. In a paid plan they expire after two years, so then the policy has to change first. The log expires after 14
  days.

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

How many people are new, and what do they use on the first day? How many of them get to games of their own, to an
analysed game, to an opened report, and to trying a mistake again? Where do they stop, and how long does it take?

| Event | When | What it says |
| --- | --- | --- |
| `games:source_add` | The first games of a player have come from a site, or new ones from a file | `source` |
| `games:player_claim` | Somebody has said which player they are: when adding one, on their page, in their menu, or where a page needs their games. `file`: a name from their files | `source` |
| `games:analysis_finish` | The first, tenth or hundredth game since the app was started has been analysed | `games` |
| `games:report_open` | The report on an analysed game is open | `is_own` |
| `games:practice_start` | Somebody begins to practise the mistakes of a game in its report | |

It begins with an `app:visit_start` whose `days_of_use` is `0`. The last step is `training:exercise_finish` with the
`kind` `mistake`, in a report or in the training.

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
| `app:visit_start` | Somebody opens the app, or comes back to it after more than 30 minutes elsewhere. Switching the statistics on begins a visit too | `days_of_use` |
| `app:visit_continue` | They have been in the app for so many minutes of this visit. On a computer, that is while its window is the active one | `minutes` |
| `play:game_start` | A game against the computer begins | `opponent`, `opponent_level`, `start`, `has_clock` |
| `play:game_finish` | It is over, or left for another | `opponent`, `opponent_level`, `result`, `moves` |
| `training:exercise_finish` | An exercise is over | `kind`, `is_solved`, `level`, `place` |
| `training:run_finish` | A run of Puzzle Streak or Puzzle Storm is over | `kind`, `score`, `end` |
| `training:cycle_finish` | Somebody is through a set of Woodpecker once more | `cycle` |

### Retention

Who comes back after 1, 7 and 30 days, by what they used on the first day, and by system?

This needs no event of its own. It begins with the first `app:visit_start` whose `days_of_use` is `0`, and every later
one is coming back.

### Reliability, versions and systems

What does not work, and how often? How fast do new versions spread, and which systems and sizes matter?

| Event | When | What it says |
| --- | --- | --- |
| `app:download_finish` | A download is over, or somebody did not want it | `download`, `outcome` |
| `app:action_fail` | Something did not work. The same problem counts once in a visit | `part`, `problem` |

Versions, systems and sizes are in every event.

### Scanning boards

How well does RookLab read the pictures that people really have? Nothing of a picture or a position is ever sent, so what
they correct is all that we know about it.

| Event | When | What it says |
| --- | --- | --- |
| `scan:picture_read` | RookLab has looked at a picture, or at the whole screen | `boards` |
| `scan:position_use` | Somebody does something with a position from a picture, such as opening it on the board. Once for each board that was found | `corrections` |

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
| `area` | `board`, `engine`, `games`, `insights`, `puzzles`, `streak`, `storm`, `woodpecker`, `spaced`, `mistakes`, `openings`, `traps`, `own_puzzles`, `studies`, `scan`, `sheets`, `play`, `books`, `documents`, `look` | A page that is open. `engine`: it has looked at a position on the board. `play`: there is a game against the computer. `books`: a game of a book that is a PGN file. `documents`: a PDF, an ePub or a DjVu, or the search through their diagrams. `look`: a colour, a board or pieces were chosen |
| `boards` | `0`, `1`, `2+` | How many were found |
| `corrections` | `0`, `1`, `2-4`, `5+` | On how many squares they have put something else than RookLab had read |
| `cycle` | `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8+` | How often they have solved this set by now. The plan is seven times |
| `days_of_use` | `0`, `1-6`, `7-29`, `30+` | How many days ago they first opened the app. If it was there before it counted anything: how many days ago it kept the first game, book or result |
| `decision` | `keep`, `leave_out`, `review` | `review`: they took back an earlier decision. `keep` was sent until version 1.11.1 |
| `download` | `stockfish`, `maia`, `puzzles100k`, `puzzles1m`, `puzzles_all` | |
| `end` | `time_up`, `mistake`, `out_of_puzzles`, `stopped` | Why a run is over |
| `games` | `1`, `10`, `100` | How many were analysed since the app was started |
| `has_clock` | `true`, `false` | |
| `is_own` | `true`, `false` | Whether the app knows which side they played |
| `is_solved` | `true`, `false` | Whether every move was right at once, without help |
| `item` | `player`, `opening`, `game`, `own_puzzle` | A puzzle from their games is never removed, but the decision about it can be undone |
| `kind` | `puzzle`, `woodpecker`, `spaced`, `mistake`, `opening`, `trap`, `own_puzzle`, `streak`, `storm` | The last two are runs, the others exercises. `woodpecker`: a puzzle in a set that comes again and again. `spaced`: a puzzle that comes back by spaced repetition |
| `level` | `0-999`, `1000-1399`, `1400-1799`, `1800-2199`, `2200+` | The rating of a puzzle. Other exercises have none |
| `minutes` | `1`, `5`, `15`, `60` | |
| `moves` | `0-9`, `10-29`, `30-59`, `60+` | Those of both sides |
| `opponent` | `maia`, `stockfish`, `comet`, `magnet`, `spark`, `granite`, `clamp`, `frost`, `mirage`, `echo`, `turochamp`, `bernstein`, `sargon` | |
| `opponent_level` | `0-999`, `1000-1399`, `1400-1799`, `1800-2199`, `2200+`, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8` | The rating of Maia and the characters. The level of Stockfish and the programs of the past |
| `outcome` | `done`, `failed`, `cancelled`, `refused` | `refused`: they did not want it when RookLab asked |
| `part` | `download`, `engine`, `maia`, `update`, `storage`, `feedback`, `lichess`, `chess_com` | What did not work |
| `place` | `training`, `report` | Where the exercise was |
| `problem` | `no_such_player`, `not_connected`, `too_many_requests`, `site_failed`, `wrong_file`, `no_room`, `not_saved`, `app_closed`, `odd_answer`, `other_window`, `not_replaced`, `not_started`, `broken`, `refused`, `blocked`, `conflict`, `incompatible`, `failed` | The kinds of problems that the code tells apart, never a message. `blocked`, `conflict` and `incompatible`: why Android has not installed a new version, which is `refused` if it does not say. Up to version 1.15.1 it was always that. `app_closed`: the app ended in the middle of a download, which it finds out at the next start. `failed` is all that is known about the others |
| `result` | `won`, `lost`, `drawn`, `unfinished` | `unfinished`: they left the game for another |
| `score` | `0-4`, `5-9`, `10-19`, `20-39`, `40+` | |
| `source` | `lichess`, `chess_com`, `file` | |
| `start` | `ordinary`, `chess960`, `position` | The position that a game began with |
| `way` | `button`, `menu` | |

## Errors and crashes

An `app:action_fail` says that something does not work, but not why. So when something goes wrong in the code itself,
RookLab also sends a report with the name that PostHog has for it: `$exception`. PostHog shows these under
*Error tracking*. It puts the same errors together, and says how many people have them, and since which version.

| Name | Value | What it is for |
| --- | --- | --- |
| `$exception_list` | The name of its class, such as `StateError`; when it happened, in words from the code, such as `while reading the settings`; a number or a name from the code if it has one, such as `SQLite 11`; and up to 50 places in the code: function, file and line | what to repair, and where |
| `$exception_level` | `error`, or `fatal` after a crash | what comes first |
| `$exception_steps` | The last 20 lines of the [log](#the-log) before it | how to make it happen again |
| `session_id` | A random number for this visit | finds the [log](#the-log) of it |
| `page` | The page that was open, as its address is in the code: `/games/players/:site/:name` | which page has a problem |
| `processor` | Such as `arm64` or `x64` | a library can have a problem on only one kind |
| `system_version` | Such as `14`, or `10.0.26300` | a version of a system can have a problem |

- **Never the text of an error.** There can be the name of a player, a file or a game in it. `ErrorLog` in
  `lib/app/error_log.dart` takes only what comes from our own code or that of Dart, and the places without their folders.
  A page is named as in the code, so nobody can see whose page or which book it was.
- **Once in a visit** for the same error, and no more than 20 of them. What is meant to happen is no error: no connection,
  a player who does not exist, a text that is no game.
- **A crash** cannot be told while it happens, so RookLab does it at the next start. On Android it asks the system how it
  has ended: a crash in Kotlin or in a library such as Stockfish, no answer for several seconds, or too little memory
  while it was open. On Windows, the program notes the kind of crash and the places in its libraries. On Linux, macOS and
  iOS nobody knows of such crashes, only of the errors in Dart, which are most of them.
- **If it does not even start,** it is told as well.
- **The troubles of another engine** that the user has chosen are not ours, and are not told.

## The log

An error says where it was, and the log what led to it: whether the engine had just started, how far a download had got,
or what Lichess had answered. RookLab writes down such things as they happen, and keeps the last 100 lines on the device,
in `statistics.json`.

**The log is sent only when something goes wrong:** with an error or a crash, and with a line of the level `warn`. Then
all the lines go along that were not sent yet. As long as all is well, nobody ever gets any of it. PostHog shows it under
*Logs*, and has the errors of the same visit next to each line.

| Line | Level | What it says | What it is for |
| --- | --- | --- | --- |
| `the app has started` | `info` | `milliseconds` | how long it took until the first page was there |
| `the app took long to start` | `warn` | `milliseconds` | the same, if it was 10 seconds or more |
| `the app is out of sight` | `info` | | phones take the connection and the processor away from it then |
| `the app is in sight again` | `info` | | |
| `the app stood still` | `warn` | `build_milliseconds`, `draw_milliseconds` | nothing moved for a second or more. Android tells of that only if the app ends because of it, and no other system does |
| `the system is short of memory` | `info` | | why the system may end the app |
| `the engine is asked for` | `info` | | with the next one: how long it takes to start |
| `the engine has started` | `info` | `threads`, `megabytes` | what it got of the device |
| `Maia is asked for` | `info` | | |
| `Maia has started` | `info` | | |
| `the analysis of games begins` | `info` | `games` | the engine is busy for long |
| `the analysis of games has ended` | `info` | | |
| `a download begins` | `info` | `download` | |
| `a download is there` | `info` | `download` | |
| `a download was stopped` | `info` | `download` | the user did not want to wait |
| `a download has failed` | `warn` | `download`, `problem`, `megabytes` | how far it got, and why not further |
| `the connection was lost in a file, which goes on` | `info` | | whether the connection is to blame |
| `a new version of the app` | `info` | `step` | where an update gets stuck |
| `a new version could not be had` | `warn` | `problem` | |
| `a site has answered` | `info` | `site`, `status`, `milliseconds` | whether a site is slow |
| `a site did not want to answer` | `warn` | `site`, `status`, `milliseconds` | why: `429` is too many requests, `403` is that it does not want us |
| `a site has not answered` | `info` | `site`, `milliseconds` | there is no connection, or the site is down |

The pages, the events and the errors are in it too, in the order in which they happened: a page as its address in the
code, an event as above, and an error with its class and the words from the code.

| Fact | Values |
| --- | --- |
| `build_milliseconds` | a number |
| `download` | `stockfish`, `maia`, `puzzles100k`, `puzzles1m`, `puzzles_all` |
| `draw_milliseconds` | a number |
| `games` | a number |
| `megabytes` | a number |
| `milliseconds` | a number |
| `problem` | `not_connected`, `site_failed`, `wrong_file`, `no_room`, `not_saved`, `app_closed`, `odd_answer`, `other_window`, `not_replaced`, `not_started`, `broken`, `refused`, `blocked`, `conflict`, `incompatible` |
| `site` | `lichess`, `chess_com`, `github`, `rooklab`, `other` |
| `status` | a number, as HTTP has them |
| `step` | `asked`, `none`, `found`, `by_hand`, `arriving`, `preparing`, `ready`, `installing` |
| `threads` | a number |

These numbers are exact and not ranges, because they are about the app and not about the user.

Each line has its time, and these:

| Name | Value |
| --- | --- |
| `posthogDistinctId` | the random number of the device, as in `distinct_id` |
| `sessionId` | the random number of the visit, as in `session_id` |
| `service.name` | `rooklab` |
| `service.version` | the version of the app |
| `deployment.environment` | `production`, or `test` if it does not come from a release |
| `system`, `system_version`, `processor`, `layout` | as above |

- **There is no way to write something else.** Like `Event`, a `LogLine` has a constructor for each line, and none of them
  takes a text. A site is named, and its address, in which there can be a player, is not.
- **Not too much:** no more than 20 times in a visit because of a `warn`, and no more than 20 parts wait for a
  connection, for 14 days at most.
- **PostHog keeps it for 14 days,** and 10 GB in a month are free. If that is not enough, it takes no more of it, and the
  events go on.
- **A line that arrives more than a day late** gets the time at which it arrives. PostHog has the right one as
  `posthog.original_timestamp`.
- **If the answer of PostHog is lost,** it has some lines twice. It does not notice that, as it does with events.

## What the numbers cannot tell

- What is done without a connection arrives later, so the numbers of the last days can still grow. It is missing if the
  device has no connection for more than 14 days, if more than 200 events wait, or if nobody opens the app again.
- Versions 1.9.0 to 1.11.0 dropped what they could not send for lack of a connection. If that was the first
  `app:visit_start` of somebody, the charts on new and returning people leave them out.
- Up to version 1.15.1, there are no errors and crashes, and no log. That there are none does not mean that there were none.
- Up to version 1.15.0, a download also failed with `not_connected` if somebody on a phone turned to another app for
  more than a few seconds. Since then, it goes on when they are back.
- Whoever switches the statistics off is missing from then on, and nobody knows how many do.
- What somebody did with version 1.8.0 or an older one is not known, only for about how long they have had the app.
- Somebody with two devices counts as two people, and so does whoever switches the statistics off and on again.

## A build that sends

```sh
flutter run --release -d linux --dart-define=POSTHOG_KEY=phc_… --dart-define=POSTHOG_TEST=true
```

- `POSTHOG_KEY` is the key of a project in PostHog. Without it there is no setting, and nothing is counted.
- `POSTHOG_HOST` is where the events go, if that is not `https://us.i.posthog.com`. With a server of your own, you can
  look at them without PostHog.
- `POSTHOG_TEST=true` marks the events with `is_test`. Everything that is not a release build does so anyway.

CI gives the key to the builds of a release, from the variable `POSTHOG_KEY` of the repository. It only allows to send
events, and is in every app that we publish, so it is no secret. All the same, it must not be in the code: what others
build from it is not ours to count.

Before the first release for iOS, the backups of iPhones have to leave out `statistics.json`, as those of Android do,
and a privacy manifest has to tell Apple what is sent. Its App Store also wants people to agree before an app counts
what they do, even if nobody is known ([5.1.1](https://developer.apple.com/app-store/review/guidelines/#5.1.1)). So that
release has to ask them, or go without the key.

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
2. Count it where it happens, with `ref.read(countProvider)(Event.…)`. That does nothing if it is switched off.
3. Add it here and to the privacy policy, `site/privacy.html`, and change the date there. The policy is what tells people
   about it, so it has to be on the website before the version that counts it.
4. Test it in `test/app/usage_test.dart`, which insists on a test for every event.

An error needs none of that. Whatever goes through `FlutterError.reportError` or `reportStorageError`, or is not caught
at all, is told by itself. Say in the `context` what the app was doing, and never put anything of the user there.

Never change a name or a value that was released. The charts look for it, and older versions go on sending it.
