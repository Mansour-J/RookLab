# The films and the pictures of the website

Everything in them is the real app, filmed while a test uses it, and it looks as it does after the installation. When
that changes, take them again. The colours of the website are those of the app too. They are in `site/style.css`, the
`theme-color` of each page, `tool/site_images.py` and `stage/stage.css`, and the board of the first scene is in
`stage/film.js`.

## The pictures

```sh
export BOOK=…/chess-fundamentals.pgn    # a free book of the app: see lib/features/books/free_books.dart
export STOCKFISH=…/stockfish            # the program: https://stockfishchess.org

flutter test tool/film/pictures_test.dart    # build/film/pictures
flutter test tool/film/shots_test.dart       # build/film/pictures/shots, of which the website shows some
python tool/site_images.py                   # site/img
```

`--name phone` takes only the pictures whose names have that in them, and `site_images.py phone` makes only theirs.

The player `CastleAndTea` and the 56 games in `games.json` are made up. So is everybody they play against.

## The first film

It was on the website until 1.14.0, and shows the app as it was in 1.10.0. What makes it is also what makes the newer
ones, which are [below](#the-films-about-the-sections). It needs `ffmpeg`, Chrome, Node 22 or newer, and Python with
`numpy scipy soundfile pyloudnorm`.

```sh
flutter test tool/film/takes_test.dart       # films the app: build/film/takes
node tool/film/render.mjs --stills 12,30     # single moments, to look at: build/film/stills
node tool/film/render.mjs                    # all pictures: build/film/pictures.mkv
node tool/film/render.mjs --sounds           # when the app makes which sound: build/film/cues.json
python tool/film/mix.py prelude.flac         # build/film/sound.wav and captions.vtt

ffmpeg -i build/film/pictures.mkv -i build/film/sound.wav \
  -vf 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709' \
  -c:v libx264 -preset veryslow -tune animation -crf 30 -maxrate 4M -bufsize 8M -g 300 -refs 4 -level 4.2 \
  -c:a aac -b:a 128k -movflags +faststart -map_metadata -1 rooklab.mp4
```

- `takes_test.dart` says what happens in the app, and `scenes.dart`, `crew.dart` and `camera.dart` help it. A take
  has sixty pictures for each second of the app's own time, however long they take to make.
- `stage/film.js` puts the takes, the headings and the camera moves together. To look at it, serve the repository
  with `python -m http.server`, and open `/tool/film/stage/index.html?at=12` for a moment, or `?play` for all of it
  once the sound is mixed.

## The films about the sections

There is one about everything, `main`, and one each about `today`, `play`, `games`, `books` and `threats`. They are on
the first page of the website, but not in the repository, because they would stay in its history for good.
`films/play.json` has the text of a film, `stage/films/play.js` its scenes, and `voice/play` its voice.

```sh
flutter test tool/film/section_takes_test.dart    # the scenes that the first film does not have
python tool/film/narrate.py QWEN WHISPER --films play    # only if the text has changed

node tool/film/render.mjs --film play             # build/film/play/pictures.mkv
python tool/film/mix.py prelude.flac play         # build/film/play/sound.wav and captions.vtt
```

Then put them together with `ffmpeg`, as above, but with `-crf 20 -maxrate 12M -bufsize 24M`.
`TAKES=maia,bots` in the environment films only these scenes, here and in `takes_test.dart`. Several checkouts can share
the work, because each scene is a folder of its own.

To publish them, make a release on GitHub with the six files, such as `films-2027-01`, and never mark it as the latest:
the app looks there for updates. Name it in `fetch.sh`, put the checksums into `films.sha256`, and copy the captions to
`site/film`. Netlify runs `fetch.sh`, which gets the films and checks them. The covers in `site/film` are the pictures
at 88 seconds of `main`, 3.6 of `today`, 12.5 of `play`, 11 of `games`, 18 of `books`, and 50 of `threats`.

The stage shows parts of the screen by their place. When a page of the app looks different, they have to move, too:
`render.mjs --stills` shows it at once. `stage/film.js`, the first film, still has the places of 1.10.0.

The music is the same, without some of its bars: `stage/parts.js` says which. After bar 11 and after bar 19 the harmony
allows that.

The screenshots that go with them, as they are and with a headline:

```sh
flutter test tool/film/shots_test.dart                                             # build/film/pictures/shots
node tool/film/render.mjs --film cards --cards build/film/cards --width 3840       # build/film/cards
```

## The voice

It is synthetic. `narration.json` and those in `films` have the texts, and when each line begins. If one changes, change
it on the first page of the website too. A test compares that with the captions.

```sh
pip install qwen-tts faster-whisper speechmos librosa
python tool/film/narrate.py …/Qwen3-TTS-12Hz-1.7B-Base …/faster-whisper-small.en end    # only the line "end"
```

Both models are on Hugging Face, from `Qwen` and `Systran`. It is much quicker with an NVIDIA card and the PyTorch
for it. The voice is nobody's: Qwen3-TTS-12Hz-1.7B-VoiceDesign made `voice/sample.opus` from the description in
`narration.json`, and every line imitates that.

## The music

Prelude No. 1 in C major, BWV 846, by Johann Sebastian Bach, from the
[Open Well-Tempered Clavier](https://archive.org/details/bach-well-tempered-clavier-book-1), played by Kimiko
Ishizaka and given to everybody under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The file is
`Prelude No. 1 in C major, BWV 846.flac`, with the SHA-256
`72322c98973c0d29585600b58c2a39e187050c4068007b7f345f61f90040746a`.

The cuts of the film are on its bars, so another recording needs other times in `stage/film.js`.
