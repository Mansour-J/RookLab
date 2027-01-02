# Third-party notices

RookLab's own code is licensed under GPL-3.0-or-later, with the additional terms in [NOTICE.md](NOTICE.md).
It ships with the work of others listed here. The complete licence texts are in the app, under Settings → Open-source licences.

`chessground` and `dartchess` are published under GPL-3.0 without "or later", so the app as a whole
is distributed under version 3 of the GPL.

## Packages

| Package | Licence | Copyright | Used for |
| --- | --- | --- | --- |
| `archive` | MIT | Brendan Duncan | unpacking books in the ePub format |
| `chessground` | GPL-3.0 | the Lichess contributors | the board. Modified: see [ROOKLAB_CHANGES.md](third_party/chessground/ROOKLAB_CHANGES.md) |
| `clock` | Apache-2.0 | the Dart project authors | measuring time on the chess clock |
| `crypto` | BSD-3-Clause | the Dart project authors | checking downloads |
| `dartchess` | GPL-3.0 | the Lichess contributors | the rules of chess, FEN and move notation |
| `ffi` | BSD-3-Clause | the Dart project authors | calling PDFium |
| `file_selector` | BSD-3-Clause | the Flutter Authors | choosing files to import |
| `flutter`, `flutter_localizations` | BSD-3-Clause | the Flutter Authors | the app framework |
| `flutter_riverpod` | MIT | Remi Rousselet | state management |
| `flutter_soloud` | MIT, with parts under zlib, BSD and Apache-2.0 | the flutter_soloud authors, Jari Komppa (SoLoud) and others | playing sounds |
| `go_router` | BSD-3-Clause | the Flutter Authors | navigation |
| `html` | MIT | the html5lib and Dart project authors | reading the chapters of books in the ePub format |
| `image_picker` | BSD-3-Clause and Apache-2.0 | the Flutter Authors | taking a photo, and choosing one on phones |
| `intl` | BSD-3-Clause | the Dart project authors | translated texts |
| `material_ui` | BSD-3-Clause | the Flutter Authors | user interface components |
| `multistockfish` | GPL-3.0 | the Lichess contributors | running Stockfish on Android and iOS |
| `path_parsing` | MIT | Dan Field | drawing the pieces of a sheet on the screen |
| `path_provider` | BSD-3-Clause | the Flutter Authors | finding the settings folder |
| `pdfium_flutter` | MIT | Takashi Kawasaki | drawing the pages of PDFs. Comes with [PDFium](#pdfium) |
| `pdf` | Apache-2.0 | David PHAM-VAN | writing sheets with exercises |
| `shared_preferences` | BSD-3-Clause | the Flutter Authors | storing settings |
| `sqlite3` | MIT | Simon Binder | storing games. Comes with [SQLite](https://sqlite.org/copyright.html), which is in the public domain |

The packages that these depend on are all under the MIT, BSD-3-Clause or Apache-2.0 licence.

## Stockfish

[Stockfish 19](https://github.com/official-stockfish/Stockfish/tree/sf_19) is by the Stockfish
developers, under GPL-3.0. That link is also its complete source code.

- The app for macOS comes with the official program, unchanged. Those for Windows and Linux download it
  from its release on GitHub when the user wants it.
- The apps for Android and iOS contain it as a library, built from the source in
  [multistockfish_light 0.2.1](https://github.com/lichess-org/dart-multistockfish). It uses the smaller
  network `nn-61e7af4bb97d.nnue` from [tests.stockfishchess.org](https://tests.stockfishchess.org/nns).

The neural networks were trained on data of the [Leela Chess Zero](https://lczero.org) project, which is
available under the Open Database License.

## PDFium

[PDFium](https://pdfium.googlesource.com/pdfium/) is by the PDFium authors and Foxit, under the BSD-3-Clause and the
Apache-2.0 licence. The app contains it as a library that was built by
[pdfium-binaries](https://github.com/bblanchon/pdfium-binaries) (Android, Linux, Windows) or
[pdfium-xcframework](https://github.com/espresso3389/pdfium-xcframework) (iOS, macOS). In it are parts of Abseil, AGG,
dragonbox, fast_float, FreeType, HarfBuzz, Highway, ICU, libjpeg-turbo, libpng, Little CMS, LLVM, OpenJPEG, simdutf and
zlib, and for Android also of Catapult, cpu_features and libunwind, which are all under licences that go with the GPL.
Their texts are in `tool/pdfium/LICENSE.txt` and in the app, as the one for Android has them in its
[release](https://github.com/bblanchon/pdfium-binaries/releases/tag/chromium%2F8125).

## DjVu

What reads DjVu files in `lib/documents/djvu` was written for RookLab, from the
[specification](https://www.epapyrus.jp/docs/techinfo/DjVu3Spec.pdf) by LizardTech. It has no code of
[DjVuLibre](https://djvu.sourceforge.net), by Léon Bottou, Yann LeCun and others, under GPL-2.0-or-later. But the results were
compared with those of that program, and it has packed two small pictures of our own for the tests.

## Maia

[Maia-3](https://github.com/CSSLab/maia3) is by Daniel Monroe, George Eilender, Philip Chalmers, Zhenwei
Tang and Ashton Anderson of the CSSLab, University of Toronto, under the GNU Affero General Public License,
version 3 (AGPL-3.0).

- `assets/maia/maia3-5m.bin` is the network
  [Maia3-5M](https://huggingface.co/UofTCSSLab/Maia3-5M), with its numbers in half precision.
  `tool/convert_maia.py` makes it from the original.
- `lib/maia/network.dart` runs it. It is a translation of the authors' program into Dart, and stays under
  the AGPL-3.0.

Section 13 of the GPL-3.0 allows combining the two. The AGPL-3.0 keeps applying to the part that is Maia. Its
extra condition is about programs that people use over a network, which RookLab is not.

## Morlock

The three chess programs of the past in `lib/bots` were written anew in Dart, after the ones in
[Morlock](https://github.com/herohde/morlock), copyright (c) 2021 Henning Rohde, which is under the MIT licence.
Each file names the original. `test/bots/classics.json` holds what those think of some positions, to compare ours
with. None of the code comes from the programs themselves, which are by others:

| Program | Year | By |
| --- | --- | --- |
| Turochamp | 1948 | Alan Turing and David Champernowne |
| Bernstein | 1957 | Alex Bernstein, Michael de V. Roberts, Timothy Arbuckle and Martin Belsky |
| Sargon | 1978 | Dan and Kathe Spracklen |

## Lichess Mobile

The rules of Puzzle Streak and Puzzle Storm in `lib/training/streak.dart` and `lib/training/storm.dart` are
derived from [Lichess Mobile](https://github.com/lichess-org/mobile), copyright (c) 2022-2023 Lichess Mobile
contributors, which is under GPL-3.0-or-later. The code was rewritten, and both files name the originals. How the
ratings of the puzzles rise follows the numbers in the [server of Lichess](https://github.com/lichess-org/lila).
RookLab is not made or endorsed by Lichess.

## BlunderFind

What RookLab looks for in many games, and several of the rules and limits for it in `lib/insights`, follow
[BlunderFind](https://github.com/blunderfind/BlunderFind), which is under GPL-3.0-or-later. The code was
written anew in Dart.

## Training material

From [Lichess](https://database.lichess.org), which gives it to the public domain (CC0-1.0):

- the puzzles, a selection from the Lichess puzzle database
- how often moves are played in the opening, counted from rated games of November 2026
- the [names of the openings](https://github.com/lichess-org/chess-openings)

`tool/select_puzzles.py` and `tool/build_openings.dart` make the files in `assets/training` from these.

The puzzle databases that the app can download are from the same puzzle database, in the version of December
2026, and are in the public domain (CC0-1.0) too. `tool/build_puzzle_files.py` makes them.

## Books

The app can download three books. They are not part of it. `tool/build_books.py` makes them:

| Book | From | Licence |
| --- | --- | --- |
| *Chess Fundamentals* | José Raúl Capablanca, 1921 | public domain |
| *The Blue Book of Chess* | Howard Staunton and others, edition of 1910 | public domain |
| *Famous Games and World Championships* | contributors to Wikipedia and Wikimedia Commons, collected by [Kingfisher](https://github.com/mardakurt/kingfisher) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |

- The authors of the first two died in 1942 and 1874. Their books are in the public domain in the United States,
  and wherever copyright ends 80 years after the death of the author or sooner.
- In *Chess Fundamentals*, the moves were turned from descriptive into algebraic notation, and the preface of a
  later edition and the diagrams were left out. Of *The Blue Book of Chess* there are only the illustrative games.
- Every one of the famous games names the page and the revision that it is from. We have left out one game that was
  not complete, and corrected a few names. The file is under the same licence.

## Chess pieces

| Set | Designer | Licence |
| --- | --- | --- |
| `cburnett` | Colin M.L. Burnett | GPL-2.0-or-later |
| `merida` | Armando Hernandez Marroquin | GPL-2.0-or-later |
| `kosal` | [Kosal Sen](https://github.com/philatype/kosal) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `staunty` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `monarchy` | [slither77](https://github.com/slither77) | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `celtic` | [Maurizio Monge](https://github.com/maurimo/chess-art) | MIT |

The images come from `chessground`, for which Lichess converted them from SVG to WebP. Designers and
licences are those recorded in
[Lichess's COPYING.md](https://github.com/lichess-org/lila/blob/master/COPYING.md), and for `kosal` those
of its designer.

The pieces on sheets with exercises are the same `cburnett`, as shapes in `lib/sheets/piece_shapes.dart`. They come from
[python-chess](https://github.com/niklasf/python-chess), which has them from Wikimedia Commons, also under the GPL.

`staunty` and `monarchy` may not be used commercially, so they are not free software. They are separate
works that the app only shows. Whoever wants to sell RookLab has to take them out first.

## Boards and pieces of ShareChess

[ShareChess](https://github.com/sharechess/sharechess) is by [caderek](https://github.com/caderek), under
GPL-3.0. We have these from it, converted by `tool/import_sharechess.py`:

- The colours of its boards and borders, under GPL-3.0
- Its textures, in `assets/boards`, under
  [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)
- The pieces below, in `assets/pieces`. The variants in other colours are by caderek, under the licence of the
  original pieces

| Pieces | Designer | Licence |
| --- | --- | --- |
| `alfarishy` | Jordan Alfarishy | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `anarchy` | caderek | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `caliente` | Leonid Gordenin "avi" | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `california` | Jerry S. | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `cardinal` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `cburnett` | Colin M.L. Burnett | [GPL-2.0-or-later](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html) |
| `checkers` | caderek | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `chessnut` | Alexis Luengas | [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) |
| `dmuysi` | Zach Bogart | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `dubrovny` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `echiquier` | Vincent Tellier | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| `fantasy` | Maurizio Monge | [MIT](https://github.com/maurimo/chess-art/blob/main/LICENSE) |
| `fly-or-dream` | DG-RA | [public domain](https://creativecommons.org/publicdomain/mark/1.0/) |
| `fresca` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `gioco` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `governor` | the lila authors | [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.html) |
| `horsey` | cham, michael1241 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `icon54` | icon 54 | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `icpieces` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `kosal` | Philatype | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `letters` | caderek | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `libra` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `maestro` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `merida` | Armando Hernandez Marroquin | [GPL-2.0-or-later](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html) |
| `pirouetti` | pirouetti | [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.html) |
| `pixel` | therealqtpi | [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.html) |
| `qootee` | Zaphroz | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `saakyan` | Sergey Saakyan | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `shapes` | flugsio | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| `spatial` | Maurizio Monge | [MIT](https://github.com/maurimo/chess-art/blob/main/LICENSE) |
| `staunty` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `symmetric` | the lichobile authors | [GPL-3.0](https://www.gnu.org/licenses/gpl-3.0.html) |
| `tatiana` | sadsnake1 | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) |
| `trendy` | Benjamin Kinard | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `vecon` | vecon | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |

What is under CC BY-NC-SA may not be used commercially, so it is not free software. The same goes for it as
for `staunty` and `monarchy`. ShareChess has more pieces, which are called "freeware" or are for personal use.
RookLab leaves them out, because nobody has said that others may change them and pass them on.

The networks in `assets/scanner/eyes.bin` are RookLab's own. They have learnt to read chessboards from pictures that
`tool/scanner` draws with the boards and pieces above, also with those under CC BY-NC-SA. The file holds no picture of
them, only what the networks know about how chess pieces look. Whoever wants to be sure for a commercial use can leave
these sets out in `tool/scanner/artwork.py` and train again, which takes about an hour.

## Sounds

| Set | Author | Licence |
| --- | --- | --- |
| `futuristic` | [Enigmahack](https://github.com/Enigmahack) | [AGPL-3.0-or-later](assets/sounds/LICENSE.txt) |
| `nes` | Enigmahack | AGPL-3.0-or-later |
| `piano` | Enigmahack | AGPL-3.0-or-later |
| `sfx` | Enigmahack | AGPL-3.0-or-later |

They come from [Lichess](https://github.com/lichess-org/lila/tree/master/public/sound) and are unchanged.
Section 13 of the GPL allows combining them with RookLab. The set `wood` is RookLab's own, made by
`tool/make_sounds.dart`. The set that Lichess plays by default is not free software, so RookLab does not
have it.

## Fonts

| Font | Copyright | Licence |
| --- | --- | --- |
| [Atkinson Hyperlegible Next](https://github.com/googlefonts/atkinson-hyperlegible-next) | the Atkinson Hyperlegible Next Project Authors | [OFL-1.1](assets/fonts/LICENSE.txt) |
| RookLab Figurines, the solid chess pieces of [DejaVu Sans](https://dejavu-fonts.github.io) | Bitstream, Tavmjong Bah and the DejaVu contributors | [Bitstream Vera licence](assets/fonts/LICENSE-figurines.txt) |
| [Material Icons](https://github.com/google/material-design-icons) | Google | Apache-2.0 |

## The film on the website

This is not in the app.

- The music is the Prelude No. 1 in C major, BWV 846, by Johann Sebastian Bach, played by Kimiko Ishizaka. It is from
  the [Open Well-Tempered Clavier](https://archive.org/details/bach-well-tempered-clavier-book-1), which is in the
  public domain (CC0-1.0).
- The voice is synthetic, made with [Qwen3-TTS](https://github.com/QwenLM/Qwen3-TTS) (Apache-2.0).
- The sounds are those of the app.

`tool/film/README.md` says how it was made.
