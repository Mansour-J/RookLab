# The film and the pictures of the website

Everything in them is the real app, filmed while a test uses it, and it looks as it does after the installation. When
that changes, take them again. The colours of the website are those of the app too. They are in `site/style.css`, the
`theme-color` of each page, `tool/site_images.py` and `stage/stage.css`, and the board of the first scene is in
`stage/film.js`.

## The pictures

```sh
export BOOK=…/chess-fundamentals.pgn    # a free book of the app: see lib/features/books/free_books.dart
export STOCKFISH=…/stockfish            # the program: https://stockfishchess.org

flutter test tool/film/pictures_test.dart    # build/film/pictures
python tool/site_images.py                   # site/img
```

`--name phone` takes only the pictures whose names have that in them.

The player `CastleAndTea` and the 56 games in `games.json` are made up. So is everybody they play against.

## The film

It needs `ffmpeg`, Chrome, Node 22 or newer, and Python with `numpy scipy soundfile pyloudnorm`.

```sh
flutter test tool/film/takes_test.dart       # films the app: build/film/takes
node tool/film/render.mjs --stills 12,30     # single moments, to look at: build/film/stills
node tool/film/render.mjs                    # all pictures: build/film/pictures.mkv
node tool/film/render.mjs --sounds           # when the app makes which sound: build/film/cues.json
python tool/film/mix.py prelude.flac         # build/film/sound.wav, and site/film/captions.vtt

ffmpeg -i build/film/pictures.mkv -i build/film/sound.wav \
  -vf 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=color_primaries=bt709:color_trc=bt709' \
  -c:v libx264 -preset veryslow -tune animation -crf 30 -maxrate 4M -bufsize 8M -g 300 -refs 4 -level 4.2 \
  -c:a aac -b:a 128k -movflags +faststart -map_metadata -1 site/film/rooklab.mp4
```

- `takes_test.dart` says what happens in the app, and `scenes.dart`, `crew.dart` and `camera.dart` help it. A take
  has sixty pictures for each second of the app's own time, however long they take to make.
- `stage/film.js` puts the takes, the headings and the camera moves together. To look at it, serve the repository
  with `python -m http.server`, and open `/tool/film/stage/index.html?at=12` for a moment, or `?play` for all of it
  once the sound is mixed.
- `site/film/poster.webp` is the picture at 10.55 seconds.

The film is in the repository, and each new one stays in its history, so do not make one for small things.

## The voice

It is synthetic. `narration.json` has the text, and when each line begins. If that changes, change the text on the
first page of the website too. A test compares it with the captions.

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
