# RookLab

A chess app for getting better at chess. Free and open source, without accounts, advertising or
tracking, and it works offline.

![The board on a desktop](docs/images/board-desktop.png)

RookLab is being built one [release](ROADMAP.md) at a time. Analysis with Stockfish, game reports,
retrying your own mistakes, puzzles, opening training and games against the computer are planned.
**Version 0.1.0 is the foundation:**

- a board on which you can play through moves for both sides, by dragging or tapping
- all the rules, including draws by repetition and the 50 and 75-move rules
- light and dark themes that follow the system or your choice
- layouts for phones, tablets and desktops

It is made for Android, iOS, Windows, macOS and Linux. So far it has been run on Windows and Android.

## Running it

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.47 or newer. `flutter doctor` tells
you what else your platform needs.

```sh
flutter pub get
flutter run -d windows    # or macos, linux, or a device from `flutter devices`
```

## Documentation

- [ROADMAP.md](ROADMAP.md): what comes when, and when a release is finished
- [ARCHITECTURE.md](ARCHITECTURE.md): how the code is organised, and why
- [CONTRIBUTING.md](CONTRIBUTING.md): how to work on it
- [CHANGELOG.md](CHANGELOG.md): what has changed
- [docs/research.md](docs/research.md): what we learned from Lichess Mobile and Chessis

## Licence

Copyright © 2026 the RookLab contributors.

RookLab is free software: you can redistribute it and/or modify it under the terms of the GNU General
Public License as published by the Free Software Foundation, either version 3 of the
[licence](LICENSE), or (at your option) any later version. It comes without any warranty.

It builds on the work of others, above all [Lichess](https://github.com/lichess-org). See
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). RookLab is not affiliated with Lichess or Chessis.
