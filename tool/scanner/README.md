# The eyes of the scanner

These programs train the three small networks with which `lib/scanner` finds chessboards in a picture and reads them.
They learn from pictures that are drawn here, from the pieces, boards, positions and texts in this repository. Nothing is
downloaded, and no picture of anybody else is used.

They need Python 3.12 with PyTorch, NumPy and Pillow, and a graphics card from NVIDIA. Everything that they write goes to
one folder of your choice, except for the result.

```sh
python tool/scanner/train.py work --name eyes --minutes 50   # start it again to go on
python tool/scanner/eyes.py work eyes some-picture.png       # what the networks see in a picture
python tool/scanner/measure.py work --name eyes              # how good they are with what they have never seen
python tool/scanner/export.py work --name eyes               # writes assets/scanner/eyes.bin
python tool/scanner/speed.py work                            # how long lib/scanner takes with that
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
