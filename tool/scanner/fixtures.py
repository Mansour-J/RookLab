"""Draws the pictures for the tests of lib/scanner, and writes down what is on them.

    python tool/scanner/fixtures.py <folder for the work>

They show pieces and boards that the networks have never seen, like those of measure.py, but only with the font of the
app for the texts.
"""

import json
import random
import sys

import numpy as np

from artwork import REPOSITORY, Artwork
from scenes import _visible, page, photograph, quarter_turns, spoil, website

FOLDER = REPOSITORY / 'test/scanner/pictures'


def main(work):
    art = Artwork(work, 'test')
    art.positions_mix = [1, 0, 0, 0, 0]
    art.fonts = [str(REPOSITORY / 'assets/fonts/AtkinsonHyperlegibleNext-Variable.ttf')]
    FOLDER.mkdir(parents=True, exist_ok=True)
    facts = {}
    for name, seed, draw in [
        ('website', 1, lambda rng: website(rng, art, 960, 600)),
        ('phone', 6, lambda rng: website(rng, art, 420, 860)),
        ('page', 10, lambda rng: page(rng, art, 900, 1260)),
        ('scan', 11, lambda rng: spoil(rng, page(rng, art, 900, 1260))),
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
        } for board in scene.boards]
    (FOLDER / 'boards.json').write_text(json.dumps(facts, indent=1) + '\n', 'utf-8')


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
