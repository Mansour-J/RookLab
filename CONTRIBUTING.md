# Contributing

## Getting started

Install [Flutter](https://docs.flutter.dev/get-started/install) 3.47 or newer, then:

```sh
flutter pub get    # also generates the code for the texts
flutter run -d windows
```

Please read [ARCHITECTURE.md](ARCHITECTURE.md) before a larger change, and open an issue first if it is
not on the [roadmap](ROADMAP.md).

## Before you commit

```sh
dart format lib test tool integration_test
flutter analyze
flutter test
```

CI runs the same, and builds the app for every platform. If you changed something that depends on the
platform, also run the integration test: `flutter test integration_test -d <device>`.

If you changed how something looks, look at it. This renders every screen at every size, in both
themes, to `build/screenshots`:

```sh
flutter test tool/screenshots_test.dart
```

## Conventions

- Test behaviour through the app, with the helpers in `test/support`. Test the rules of chess directly.
- Every text goes into `lib/l10n/app_en.arb`. We use British spelling.
- Comments say why, not what.
- Commit messages start with a verb in the imperative ("Add the move list"), and explain the reason if
  it is not obvious.

## Adding a dependency

Each one costs maintenance, so there has to be a good reason, which goes into
[ARCHITECTURE.md](ARCHITECTURE.md). It must be free software with a licence that is compatible with the
GPL version 3, and be listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The app must not
depend on proprietary services.

## Adding artwork, sounds or data

These need a free licence as well. "Free for non-commercial use" is not enough. Pieces come from
chessground: `tool/vendor_chessground.dart` explains how to add a set, and
[docs/research.md](docs/research.md) lists which ones are free.

Never edit `third_party/chessground` by hand. CI checks that it is exactly what the tool produces.

After changing the logo in `lib/design/brand_mark.dart`, run `flutter test tool/icons_test.dart` to draw
the app icons again.

## Making a release

1. Check the list in [ROADMAP.md](ROADMAP.md), and update the status there.
2. Set the version in `pubspec.yaml` and `lib/features/settings/app_version.dart`.
3. Describe the changes in [CHANGELOG.md](CHANGELOG.md).
4. Commit, and tag the commit: `git tag -a v0.1.0 -m "RookLab 0.1.0"`.

## Licence

By contributing you agree that your work is licensed under the GNU General Public License, version 3 or
(at your option) any later version. You keep the copyright.
