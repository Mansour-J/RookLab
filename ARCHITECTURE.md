# Architecture

RookLab is one Flutter app in one package. The code is divided by subject, with the parts that know
nothing of each other at the bottom and the app that ties them together at the top.

```
lib/
  main.dart        starts the app
  app/             loading what the first frame needs, the shell around the screens, the routes
  features/
    board/         the Board screen: the game on it, the move list, the commands
    settings/      the Settings screen
  chessboard/      the board, how it looks, and the layout of a board with a panel
  engine/          Stockfish: the connection to it, its answers, the settings
  chess/           games, their status, and games and moves as text, on top of dartchess
  design/          themes, motion, window sizes, the logo
  storage/         what is kept on the device
  l10n/            the texts, in .arb files
test/              follows the structure of lib
integration_test/  the real app on a real device
third_party/       chessground, with only freely licensed artwork
tool/              vendoring chessground, downloading Stockfish, drawing the app icons, taking
                   screenshots
site/              the web page
```

`android`, `ios`, `linux`, `macos` and `windows` are Flutter's own projects. We changed only what Dart
cannot reach: names, icons, launch screens, the smallest size of a window, how Android goes back, how the
Android app is signed, that the Windows app brings its C++ runtime along, and that the desktop apps contain
Stockfish.

## Who may use what

| Folder | May use |
| --- | --- |
| `chess` | dartchess. No Flutter |
| `design` | Flutter, Material |
| `storage` | Flutter, Riverpod, the plugins it wraps |
| `chessboard` | `chess`, `design`, `storage`, chessground, Riverpod |
| `engine` | dartchess, multistockfish, Riverpod, `storage` |
| `features/*` | all of the above and `l10n`, but **not another feature** |
| `app` | everything |
| `main.dart` | `app` |

`test/architecture_test.dart` enforces this table. When two features need the same thing, it moves
down: to one of the folders below `features`, or to a new one at that level.

## What happens when a piece is moved

1. `BoardView` gets a position. It asks dartchess for the legal moves and hands them to chessground,
   which lets the user make only those.
2. The move goes to `BoardController`, which plays it on the `Game`. That checks it again, works out its
   notation, and returns a *new* game. Games never change.
3. The controller publishes the new state, and the screen rebuilds. `BoardView` passes the new position
   to chessground, which animates the difference.

The board never changes position by itself, so what is on the screen is always what is in the state.

A typed move takes the same way. `readMove` finds the legal move that the text stands for, and hands it
to the controller.

## Games

A `Game` is a tree of positions with a place in it: the position on the board. The first move after a
position continues the line, the others are variations. This is also how PGN sees a game.

The nodes of the tree never change either. A change makes new nodes for the changed position and those
that lead to it, and shares the rest with the game it was made from. So an earlier version of a game
costs next to nothing to keep, which is all that undo needs.

## Games and moves as text

`readGame` takes what people paste: a position in FEN, or a PGN file, of which it reads the first game.
dartchess takes the PGN apart, but it skips what it does not know, and so makes the pawn move `f3` of
the German `Sf3`. That is why we check the text first. The rule is that **nothing gets lost in silence**:
whatever could not be read is reported, before the game replaces the one on the board.

`readMove` compares a text with all the ways to write each legal move. So it needs no rules of its own,
and it knows when a text can mean more than one move.

## The engine

```
AnalysisController   what to ask, what to remember, when to rest       features/board
Engine               one search at a time, and what comes out of it    engine
EngineConnection     lines of text to and from Stockfish               engine
```

- **`EngineConnection`** hides that Stockfish is a library inside the app on phones, and a program of its
  own on desktops. A program ends by itself when the app does, even if the app crashes, because its
  input ends. Tests put a stand-in here, so everything above is tested without an engine.
- **`Engine`** makes sure that an answer belongs to the question. An engine that is told to stop goes on
  talking for a moment, so the next search waits until it has confirmed.
- **`AnalysisController`** asks about the position on the board. It remembers what the engine said, by the
  moves that led to a position, so that going back in a game shows it at once.

Scores are turned around as soon as they are read: in the app they are always seen from White's side.

The engine runs only while someone watches `engineProvider`. While another screen is open or the app is
hidden, it rests. It leaves half of the processor alone unless the user decides otherwise.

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

`preferencesProvider` and `savedBoardProvider` have no value of their own. `loadApp` opens the files and
passes them in, because the first frame needs them. Tests start the app with the same function, and with
files in memory.

Every board in the app looks the way the user chose: `BoardView` follows the settings in
`board_appearance.dart` by itself.

## Commands

Everything that can be done on the Board screen is a `BoardCommand`, which knows its name, its icon, its
keys, and whether it would change anything. The buttons, the menu, the keyboard and the overview of the
keys are all made from these, so they always agree.

On a desktop the field for typing moves has the focus. While there is text in it, keys that are used for
editing work on the text, and otherwise on the board.

## Storage

Everything stays on the device. Only the backups that Android and iOS make, if the user has them on,
include it too.

- **Settings** are in the platform's preferences, under the names in `PreferenceKey`. An unknown or
  damaged value counts as not set. A settings file that cannot be read is set aside rather than keeping
  the app from starting.
- **The game on the board** is in `board.json`: as PGN, with the move at which it is open. It is written
  at every change, but only a few times a second, and when the app is left. That moment alone would not
  do: on Windows an app is not always told that its window closes. The file is replaced as a whole, so it
  is never half written. What could be undone is not kept.
- **Analysed games and training progress** will go into SQLite, through
  [drift](https://pub.dev/packages/drift), when the first feature needs them.

Synchronising is not planned, but must not require a rewrite. So when the database arrives, features
will reach it only through classes in `storage`, and records will get identifiers that are unique across
devices and the time they were last changed.

## Layout

Navigation depends on the width of the window (`WindowSize`): a bar at the bottom below 600, a rail at
the side from 600, and a wide rail with labels from 1200. Within a screen, widgets go by the room
they are given. `BoardLayout` tries the panel beside and below the board, and picks whichever
leaves the larger board. The engine's lines are next to the controls in both cases, so that nothing else
moves when they appear. If there is not room for everything, the board comes first, and the move list
gives way before the buttons do.

Changing the size of the window never loses anything: the navigation state moves along when the shell
changes shape.

Going back leads from the other destinations to the board. From the board it leaves the app, which stays
in the background with the game as it was.

On a phone the board reaches the edges of the screen, where a swipe means "back" on Android. `EdgePieces`
asks Android for the squares with a piece that can be dragged. It cannot ask for the whole board: an app
gets 200 dp of each edge. Lichess Mobile hides the system bars during a game to get more, but we want
people to be able to leave a board as easily as any other screen.

## Accessibility

`test/app/usability_test.dart` visits every screen at every size, in both themes, and checks contrast,
the size and labels of controls, and that nothing overflows with text at twice its size. Animations are
left out when the system asks to reduce motion (`Motion`).

A game can be played and followed without a pointer, and without seeing it: moves can be typed, every
move is read out in words (`MoveWords`), and the board describes its position (`PositionWords`). Tests
check what the app tells a screen reader. How it sounds in TalkBack, VoiceOver or Narrator has not been
checked yet.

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

### The official Stockfish on desktops, multistockfish on phones

Phones do not let an app start programs, so there the engine has to be a library, and `multistockfish`
from the Lichess developers is the one that is maintained. It does not support desktops. We could compile
Stockfish for those, but the official program is tested by many more people, and chooses the fastest code
for the processor by itself. The price is a download that is 80 MB larger. *Reconsider* if
`multistockfish` supports desktops.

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
| Features | through the real app with taps, drags and keys, with only the platform replaced |
| Layout and accessibility | every screen, at six sizes, in both themes and with three text sizes |
| Architecture, licences, versions | tests that read the source |
| The platform | `integration_test`, in CI on Android, iOS, Linux, macOS and Windows |
| The web page | that everything it links to exists |

The tests use the app's own typeface: Flutter's test font is much wider, so layouts would differ from the
real ones.
