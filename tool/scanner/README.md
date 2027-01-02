# The eyes of the scanner

These programs train the three small networks with which `lib/scanner` finds chessboards in a picture and reads them.
They learn from pictures that are drawn here, from the pieces, boards, positions and texts in this repository. Nothing is
downloaded, and no picture of anybody else is used.

They need Python 3.12 with PyTorch, NumPy and Pillow. Everything that they write goes to one folder of your choice,
except for the result. To train, they also need a graphics card from NVIDIA. Everything else runs without one, and
`train.py` does too, but far too slowly to begin from nothing.

```sh
python tool/scanner/train.py work --name eyes --minutes 50   # start it again to go on
python tool/scanner/eyes.py work eyes some-picture.png       # what the networks see in a picture
python tool/scanner/measure.py work --name eyes              # how good they are with what they have never seen
python tool/scanner/export.py work --name eyes               # writes assets/scanner/eyes.bin
python tool/scanner/speed.py work                            # how long lib/scanner takes with that
```

Instead of a name, `--name` of `measure.py` and `export.py`, the second argument of `eyes.py`, and `--start` of `train.py`
also take a file for the app, such as `assets/scanner/eyes.bin`. So nobody needs the folder of an earlier training to measure
the networks or to go on with them. `measure.py --split tune` has other pieces, boards and fonts than without it. Use it to
choose anything, and the usual one only for the numbers that you tell. Both use the fonts of the computer, so compare only
numbers from the same one.

## Going on with the training

The networks in the app are `second`. To let them learn further, on the computer with the graphics card, where
`build/eyes-training` has `second.pt`:

```sh
python tool/scanner/train.py build/eyes-training --name third --start second --nets read --counts 0,0,64 --rate 1e-3 --minutes 180
python tool/scanner/measure.py build/eyes-training --name second --count 300
python tool/scanner/measure.py build/eyes-training --name third --count 300
```

Repeat the first line until it says `Done after 18000 steps`, because it only becomes as good as it can at the end. It needs
a new name, because a training whose steps are done ends at once. If `third` is better, and no kind of picture is clearly
worse, write it into the app and raise `eyesVersion` in `lib/scanner/find_boards.dart`:

```sh
python tool/scanner/export.py build/eyes-training --name third
```

| File | What it does |
| --- | --- |
| `artwork.py` | What the pictures are drawn from, and what of that is kept away from the training |
| `boards.py` | Draws one board, as a website or a book would |
| `scenes.py` | Draws whole pictures: websites, pages, photos of them, and pictures without a board |
| `samples.py` | Makes out of them what each network learns from |
| `nets.py` | The networks. `lib/scanner/network.dart` has the same ones |
| `learning.py` | Trains them |
| `eyes.py` | Does the same as `lib/scanner/eyes.dart` |
| `measure.py` | Draws pictures with what was kept away from the training, and counts what is right |
| `export.py` | Writes the file for the app |
| `speed.py` | Compiles `lib/scanner` without Flutter, and measures how long it takes |
| `fixtures.py` | Draws the pictures for `test/scanner` |
