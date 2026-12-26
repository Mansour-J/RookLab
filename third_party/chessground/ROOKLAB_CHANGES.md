# Changes made for RookLab

This is chessground 11.1.2 by the Lichess contributors, licensed under GPL-3.0 (see `LICENSE`).
It was modified for RookLab on 2026-12-26, by `tool/vendor_chessground.dart`:

- All board textures were removed, and all piece sets except these:
  `cburnett`, `merida`, `kosal`, `staunty`, `monarchy`, `celtic`.
  Not all of the artwork in the original package has a clear licence.
- The example app, the tests and the Swift package were left out.
- `pubspec.yaml` was replaced to declare only the remaining assets.
- `NOTICES` was added, with the attribution of the remaining piece sets.
- A dragged piece is drawn in the root overlay, in `lib/src/widgets/board.dart`. In the nearest one it was
  drawn away from the pointer when that did not begin at the corner of the window.

The Dart code in `lib/` is otherwise unmodified. It still names the removed piece sets and textures, which
cannot be used: RookLab only refers to artwork through `lib/chessboard/piece_design.dart`.

Do not edit these files by hand. Change the tool and run it again.
