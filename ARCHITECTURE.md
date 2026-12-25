# Architecture

RookLab is one Flutter app in one package. The code is divided by subject, with the parts that know
nothing of each other at the bottom and the app that ties them together at the top.

```
lib/
  main.dart        opens the settings, loads the pieces and starts the app
  app/             navigation: the shell around the screens, the routes, the destinations
  features/
    board/         the Board screen
    settings/      the Settings screen, and the choice of theme
  chessboard/      the board, its looks, and the layout of a board with a panel
  chess/           games and their status, on top of dartchess
  design/          themes, motion, window sizes, the logo
  storage/         what is kept on the device
  l10n/            the texts, in .arb files
test/              follows the structure of lib
integration_test/  the real app on a real device
third_party/       chessground, with only freely licensed artwork
tool/              vendoring chessground, drawing the app icons, taking screenshots
```

`android`, `ios`, `linux`, `macos` and `windows` are Flutter's own projects. We changed only what Dart
cannot reach: names, icons, launch screens, the smallest size of a window, and what Android does when
there is nothing left to go back to.

## Who may use what

| Folder | May use |
| --- | --- |
| `chess` | dartchess. No Flutter |
| `design` | Flutter, Material |
| `chessboard` | `chess`, `design`, chessground |
| `storage` | the plugins it wraps |
| `features/*` | all of the above and `l10n`, but **not another feature** |
| `app` | everything |

`test/architecture_test.dart` enforces this table. When two features need the same thing, it moves
down: to `chess`, `chessboard` or `design`, or to a new folder at that level. The engine will get one
in Release 2.

## What happens when a piece is moved

1. `BoardView` gets a position. It asks dartchess for the legal moves and hands them to chessground,
   which lets the user make only those.
2. The move goes to `BoardController`, which plays it on the `Game`. That checks it again, works out its
   notation, and returns a *new* game. Games never change.
3. The controller publishes the new state, and the screen rebuilds. `BoardView` passes the new position
   to chessground, which animates the difference.

The board never changes position by itself, so what is on the screen is always what is in the state.

## Games

A `Game` is a tree of positions with a place in it: the position on the board. The first move after a
position continues the line, the others are variations. This is also how PGN sees a game.

The nodes of the tree never change either. A change makes new nodes for the changed position and those
that lead to it, and shares the rest with the game it was made from. So an earlier version of a game
costs next to nothing to keep, which is all that undo needs.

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

`preferencesProvider` has no value of its own. `main` opens the store and passes it in, because the
theme must be known before the first frame. Tests pass in a store in memory the same way.

## Storage

Everything stays on the device.

- **Settings** are in the platform's preferences, under the names in `PreferenceKey`. An unknown or
  damaged value counts as not set. A settings file that cannot be read is set aside rather than keeping
  the app from starting.
- **Games and training progress** will go into SQLite, through [drift](https://pub.dev/packages/drift),
  when the first feature needs them.

Synchronising is not planned, but must not require a rewrite. So when the database arrives, features
will reach it only through classes in `storage`, and records will get identifiers that are unique across
devices and the time they were last changed.

## Layout

Navigation depends on the width of the window (`WindowSize`): a bar at the bottom below 600, a rail at
the side from 600, and a wide rail with labels from 1200. Within a screen, widgets go by the room
they are given. `BoardLayout` tries the panel beside and below the board, and picks whichever
leaves the larger board.

Changing the size of the window never loses anything: the navigation state moves along when the shell
changes shape.

Going back leads from the other destinations to the board. From the board it leaves the app, which stays
in the background with the game as it was.

## Accessibility

`test/app/usability_test.dart` visits every screen at every size, in both themes, and checks contrast,
the size and labels of controls, and that nothing overflows with text at twice its size. Animations are
left out when the system asks to reduce motion (`Motion`). What is still missing is making moves with a
screen reader or the keyboard, which is part of Release 1.

## Decisions

### Flutter

One code base for five platforms, and the platform of the chess libraries we want to use. Lichess
Mobile shows that it works for a demanding chess app.

### dartchess and chessground

The libraries behind Lichess Mobile: mature, maintained and fast. We wrote no move generation, and no
board. The price is the GPL, which we want anyway.

### A copy of chessground in the repository

The published package contains every Lichess piece set, and Flutter puts all of them in the app. About
half are not free: licensed for non-commercial use only, or without a clear licence.
`tool/vendor_chessground.dart` copies the package without them, and leaves the code as it is.
*Reconsider* if chessground publishes its artwork separately.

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

### Texts in .arb files from the start

Even with English only. Adding translations later is cheap; finding every text in the code is not. The
Dart code is generated by `flutter pub get` and not in Git.

### Our own palette and typeface

Colours generated from a seed make every app look alike. Ours take the petrol of the board, and leave
red, orange and green to chess, where they will mean something. Atkinson Hyperlegible Next keeps
similar characters apart, which helps with notation such as `Bb8`.

## Testing

| What | How |
| --- | --- |
| Rules of chess | published node counts ([perft](https://www.chessprogramming.org/Perft_Results)), and an example for each rule and exception |
| Features | through the real app with taps and drags, with only the storage replaced |
| Layout and accessibility | every screen, at six sizes, in both themes and with three text sizes |
| Architecture, licences, versions | tests that read the source |
| The platform | `integration_test`, on a device |

The tests use the app's own typeface: Flutter's test font is much wider, so layouts would differ from the
real ones.
