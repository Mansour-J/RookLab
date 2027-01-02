"""Draws the pictures for the tests of lib/scanner, and writes down what is on them.

    python tool/scanner/fixtures.py <folder for the work>

They show pieces and boards that the networks have never seen, like those of measure.py, but only with the font of the
app for the texts.
"""

import json
import random
import sys
from pathlib import Path

import numpy as np

from artwork import REPOSITORY, Artwork, _write_lines
from scenes import _visible, page, photograph, quarter_turns, spoil, website

FOLDER = REPOSITORY / 'test/scanner/pictures'
WORDS = '''White has a small but lasting advantage here because the bishop is better than the knight and the rook
comes to the open file 12.Rd1 Qe7 13.Nd4 after which Black must be careful since the pawn on the sixth rank is weak 14.b3
g6 15.Bf4 and now the king walks to the centre, where it is safe as long as the queens are off the board'''.split()


def main(work):
    art = Artwork(work, 'test')
    art.positions_mix = [1, 0, 0, 0, 0]
    own = Path(work) / 'fixtures'
    own.mkdir(exist_ok=True)
    art.words = WORDS * 20
    # As if they came from the file, where sizes are texts.
    art._lines = json.loads(json.dumps(_write_lines(art.words, [own], own)))
    art.letters = np.load(own / 'letters.npy')
    art.fonts = list(art._lines)
    FOLDER.mkdir(parents=True, exist_ok=True)
    facts = {}
    for name, seed, draw in [
        ('website', 1, lambda rng: website(rng, art, 960, 600)),
        ('phone', 6, lambda rng: website(rng, art, 420, 860)),
        ('page', 10, lambda rng: page(rng, art, 900, 1260)),
        ('scan', 6, lambda rng: spoil(rng, page(rng, art, 1100, 1540))),
        ('photo', 1, lambda rng: photograph(rng, art, page(rng, art, 1000, 1400), 1100)),
        ('sideways', 7, lambda rng: quarter_turns(page(rng, art, 800, 1100), 1)),
        ('nothing', 10, lambda rng: page(rng, art, 900, 1260, with_boards=False)),
    ]:
        scene = _visible(draw(random.Random(seed)))
        scene.picture.save(FOLDER / f'{name}.webp', quality=82, method=6)
        facts[name] = [{
            'board': fen(board.pieces if board.bottom != 1 else board.pieces[::-1]),
            'bottom': 'black' if board.bottom == 1 else 'white',
            'marked': names(np.flatnonzero(board.marked), board.bottom == 1),
            'corners': board.corners.round(1).tolist(),
        } for board in in_reading_order(scene.boards)]
    (FOLDER / 'boards.json').write_text(json.dumps(facts, indent=1) + '\n', 'utf-8')


def in_reading_order(boards):
    """From the top to the bottom, and from left to right, as the app gives them."""
    rest, result = sorted(boards, key=lambda it: it.corners[:, 1].mean()), []
    while rest:
        limit = rest[0].corners[:, 1].mean() + np.linalg.norm(rest[0].corners[1] - rest[0].corners[0]) / 2
        row = [it for it in rest if it.corners[:, 1].mean() < limit]
        result += sorted(row, key=lambda it: it.corners[:, 0].mean())
        rest = rest[len(row):]
    return result


def fen(pieces):
    rows = []
    for row in range(8):
        text = ''.join('.PNBRQKpnbrqk'[it] for it in pieces[row * 8:row * 8 + 8])
        for count in range(8, 0, -1):
            text = text.replace('.' * count, str(count))
        rows.append(text)
    return '/'.join(rows)


def names(places, black_below):
    return sorted('abcdefgh'[place % 8] + str(8 - place // 8) for place in (63 - places if black_below else places))


if __name__ == '__main__':
    main(sys.argv[1])
