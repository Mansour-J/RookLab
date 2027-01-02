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
flutter test --coverage
dart tool/coverage.dart
```

The last one checks that the tests run 98% of the lines in every folder of `lib`, and lists those that they do not.

CI runs the same, builds the app for every platform, and runs the integration test there. The builds
can be downloaded from the page of the run for a week. To run that test yourself:
`flutter test integration_test -d <device>`. Run `flutter clean` before you give a release build to
somebody else after that, or files of the test end up in it.

If you changed how something looks, look at it. This renders every screen at every size, in both
themes, to `build/screenshots`:

```sh
flutter test tool/screenshots_test.dart
```

After a large change, let somebody use the app who has no plan. This taps, plays, types and goes back at random, with
another window, theme and size of the text for each seed, and says which steps led to an error:

```sh
SEEDS=1-20 STEPS=300 flutter test tool/random_use_test.dart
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

These need a free licence as well. "Free for non-commercial use" is not enough: the few exceptions that we
made for boards and pieces are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), and we do not want more.
Boards and pieces come from ShareChess through `tool/import_sharechess.py`, and pieces also from
chessground: `tool/vendor_chessground.dart` explains how to add a set, and
[docs/research.md](docs/research.md) lists which ones are free.

Never edit `third_party/chessground` by hand. CI checks that it is exactly what the tool produces.

After changing the logo in `lib/design/brand_mark.dart`, run `flutter test tool/icons_test.dart` to draw
the app icons again.

## Stockfish

On Windows and Linux the app downloads the official program (`lib/downloads/download.dart`), the build for
macOS puts it into the app (`tool/stockfish`), and those for phones build it as part of the package
`multistockfish`. Update them together, so that every platform has the same version. The integration test
downloads and starts it.

The names of the packages in `.github/workflows/ci.yml`, the folder `RookLab` in them, and `SHA256SUMS` must stay
as they are: every version that people have looks for them when it updates itself.

The file of Maia that users download is the one in `assets/maia` at the tag in `lib/downloads/download.dart`. A
new one needs a release before the app can point to it.

## The website

[rooklab.mansour.co.nz](https://rooklab.mansour.co.nz) is the folder `site`: plain HTML and CSS, without
scripts and without anything from other sites. Netlify publishes it when it changes on `main`. The header and the
footer are the same on every page, so change them on all of them. When the app looks different, take the pictures
again, as [tool/film/README.md](tool/film/README.md) explains. It also says how the films were made. They are a
[release of their own](https://github.com/Mansour-J/RookLab/releases/tag/films-2027-01), from which Netlify gets them.

## Making a release

1. Check the list in [ROADMAP.md](ROADMAP.md), and update the status there.
2. Set the version in `pubspec.yaml` and `lib/features/settings/app_version.dart`.
3. Describe the changes in [CHANGELOG.md](CHANGELOG.md).
4. See that the website still tells the truth.
5. Commit, push, and wait until CI is green.
6. Start the packages of that commit, which CI keeps for a week. Everybody has to install the new version, so one
   that does not start locks them all out.
7. Tag the commit and push the tag: `git tag -a v0.1.0 -m "RookLab 0.1.0" && git push origin v0.1.0`.
   CI builds everything again and publishes it with the text from the changelog.

CI signs the Android app with the key in the secrets of the repository, `ROOKLAB_KEYSTORE_BASE64` and
`ROOKLAB_KEYSTORE_PASSWORD`. There must be a copy somewhere safe: without that key, nobody who has the
app can ever update it.

It also builds the app with the key for the [statistics](STATISTICS.md), from the variable `POSTHOG_KEY` of the
repository. Without that variable the release counts nothing.

## Licence

By contributing you agree that your work is licensed under the GNU General Public License, version 3 or
(at your option) any later version, with the additional terms in [NOTICE.md](NOTICE.md). You keep the copyright.
