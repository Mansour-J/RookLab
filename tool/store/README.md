# The pictures for Google Play

Everything in them is the real app, photographed while a test uses it. When the app looks different, take them again.
What they say, and the words for people who cannot see them, is in [store/google-play.md](../../store/google-play.md).

```sh
export STOCKFISH=…/stockfish            # the program: https://stockfishchess.org
export CHROME=…/chrome                  # google-chrome, if this is left out

flutter test tool/store/shots_test.dart    # what the app shows: build/store/shots
node tool/store/render.mjs                 # the pictures: build/store/cards
```

- `shots_test.dart` uses the players, games and sets of puzzles of the [films](../film/README.md). `TAKES=phone-bots` in
  the environment takes only that one, and `node tool/store/render.mjs bots` makes only that picture.
- `cards.js` has the headlines, and says what goes where. To look at one, open `page.html?card=bots` in Chrome. It cuts
  the pages of the app by their heights, which have to change when a page does.
