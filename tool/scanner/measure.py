"""Measures the eyes with pictures whose pieces, boards, fonts and prints they have never seen.

    python tool/scanner/measure.py <folder for the work> --name eyes --count 400
    python tool/scanner/measure.py <folder for the work> --name assets/scanner/eyes.bin

Without a graphics card, each process that draws a picture also looks at it.
"""

import argparse
import functools
import json
import multiprocessing
import os
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from artwork import SPRITE, Artwork, find_fonts, prepare
from scenes import _visible, choose_scene, page, photograph, quarter_turns, spoil, turn, website

# Fonts for the diagrams of real books that a computer with chess programs may have. None of them is a part of this
# repository, and the networks do not learn from them: they are the closest thing to a book that nobody had to download.
DIAGRAMS = {'DiaTTCry': 'PNLRQKpnlrqk', 'DiaTTFri': 'PNLRQKpnlrqk', 'DiaTTHab': 'PNLRQKpnlrqk',
            'DiaTTOld': 'PNLRQKpnlrqk', 'DiaTTUSA': 'PNLRQKpnlrqk', 'seguisym': '♙♘♗♖♕♔♟♞♝♜♛♚', 'msgothic': '♙♘♗♖♕♔♟♞♝♜♛♚',
            'DejaVuSans': '♙♘♗♖♕♔♟♞♝♜♛♚', 'FreeSerif': '♙♘♗♖♕♔♟♞♝♜♛♚', 'NotoSansSymbols2-Regular': '♙♘♗♖♕♔♟♞♝♜♛♚'}


def font_pieces(path, letters):
    """The pieces of a font, with white paper inside of their lines."""
    size = SPRITE * 2
    pieces = []
    font = ImageFont.truetype(str(path), round(size * 0.9))
    for letter in letters:
        ink = Image.new('L', (size, size))
        left, top, right, bottom = font.getbbox(letter)
        ImageDraw.Draw(ink).text(((size - left - right) / 2, (size - top - bottom) / 2), letter, 255, font)
        # Whatever the paper around the piece does not reach is inside.
        around = ink.point(lambda v: 255 if v > 100 else 0)
        ImageDraw.floodfill(around, (0, 0), 128)
        solid = np.maximum(np.asarray(ink), np.where(np.asarray(around) == 128, 0, 255))
        grey = 255 - np.asarray(ink)
        pieces.append(np.asarray(Image.fromarray(np.uint8(np.dstack([grey] * 3 + [solid]))).resize((SPRITE, SPRITE), Image.BOX)))
    return np.stack(pieces)


@functools.lru_cache(maxsize=4)
def _art(work, kind, split, fonts):
    art = Artwork(work, split)
    # What people look at is from real games. The networks should not need that, so it is measured without, too.
    art.positions_mix = [0, 30, 40, 30, 0] if kind == 'random' else [1, 0, 0, 0, 0]
    if kind == 'fonts':
        art.prints = np.stack([font_pieces(it, DIAGRAMS[it.stem]) for it in find_fonts(DIAGRAMS, fonts)])
        art.print_sets = list(range(len(art.prints)))
    return art


KINDS = {
    'websites': 'Websites and apps, as they are on the screen',
    'random': 'The same with pieces anywhere, as they never are in a game, so without the sense for chess',
    'small': 'The same with squares of less than 20 pixels',
    'spoilt': 'Websites and apps after JPEG, scaling, blur, noise or other colours',
    'pages': 'Pages of books, as they are in a file',
    'scans': 'Scanned pages of books',
    'fonts': 'Scanned pages with the fonts of real books',
    'angles': 'Websites and pages turned by any angle',
    'screens': 'Photos of screens',
    'photos': 'Photos of pages',
    'nothing': 'Pictures without a board',
}


def draw(job):
    """One picture to measure with. It is the same one every time."""
    work, kind, index, split, fonts = job
    rng = random.Random(f'{kind} {index}')
    art = _art(work, kind, split, fonts)
    while True:
        # Nobody gives a page of a book to the app with fewer pixels than this.
        longest = rng.randint(1200, 2000) if kind in ('pages', 'scans', 'fonts', 'photos') else rng.randint(800, 1800)
        if kind in ('websites', 'random', 'small', 'spoilt', 'screens') or kind == 'angles' and index % 2:
            a, b = rng.choice([(16, 9), (16, 10), (4, 3), (3, 4), (9, 19.5), (9, 16), (1, 1)])
            size = (longest, round(longest * b / a)) if a > b else (round(longest * a / b), longest)
            scene = website(rng, art, *size)
        elif kind == 'nothing':
            scene = choose_scene(rng, art, longest, 'nothing')
        else:
            a, b = rng.choice([(5, 7), (3, 4), (2, 3)])
            scene = page(rng, art, round(longest * a / b), longest)
        if kind == 'angles':
            scene = quarter_turns(turn(rng, art, scene, rng.uniform(-45, 45)), rng.randrange(4))
        if kind in ('screens', 'photos'):
            scene = photograph(rng, art, scene, longest)
        if kind in ('scans', 'fonts') and rng.random() < 0.6:
            scene = turn(rng, art, scene, rng.gauss(0, 1.5))
        if kind in ('spoilt', 'scans', 'fonts', 'screens', 'photos'):
            scene = spoil(rng, scene)
        scene = _visible(scene)
        if kind == 'nothing':
            break
        if scene.boards and not scene.unclear:
            side = min(np.linalg.norm(it.corners[1] - it.corners[0]) for it in scene.boards) / 8
            if (side < 20) == (kind == 'small') and side >= 10:
                break
    return np.asarray(scene.picture), scene.boards


@functools.lru_cache(maxsize=1)
def _own_eyes(work, name):
    import torch
    from eyes import Eyes
    torch.set_num_threads(1)
    return Eyes(work, name)


def draw_and_look(job):
    drawn, name = job
    picture, boards = draw(drawn)
    return picture, boards, _own_eyes(drawn[0], name).look(Image.fromarray(picture))


def compare(boards, found, understand):
    """What is right and wrong about the boards that were found in one picture."""
    rows, left = [], list(range(len(found)))
    for board in boards:
        side = np.linalg.norm(board.corners - np.roll(board.corners, 1, 0), axis=1).mean() / 8
        row = {'found': False, 'squares': 0, 'whole': False}
        for i in left:
            off = np.linalg.norm(found[i][0] - board.corners, axis=1).max() / side
            if off < 0.5:
                looks, said = found[i][1:]
                best, sure = understand(looks, said)
                squares, whole, _ = (np.mean(it, 0) for it in zip(*looks))
                right = best == board.pieces
                marked = squares[:, 13] > 0
                row = {'found': True, 'off': off, 'squares': int(right.sum()), 'whole': bool(right.all()),
                       'marks': bool((marked == board.marked).all()), 'sure': sure, 'right': right,
                       'looks': looks, 'said': said, 'pieces': board.pieces,
                       'bottom': None if board.bottom < 0 else bool((whole[0] > 0) == board.bottom),
                       'wrong': [(int(a), int(b)) for a, b in zip(board.pieces[~right], best[~right])]}
                left.remove(i)
                break
        rows.append(row)
    return rows, len(left)


def main():
    options = argparse.ArgumentParser()
    options.add_argument('work')
    options.add_argument('--name', default='eyes')
    options.add_argument('--count', type=int, default=200, help='pictures of each kind')
    options.add_argument('--kinds', default=','.join(KINDS))
    options.add_argument('--split', default='test', help='tune for choosing between networks, test only for what is told')
    options.add_argument('--fonts', nargs='*', help='folders with fonts, if not those of the system')
    options.add_argument('--doubt', type=float, help='another number by which to divide the scores')
    options.add_argument('--blunt', action='store_true', help='without the sense for chess')
    options.add_argument('--workers', type=int, default=6)
    options.add_argument('--failures', help='a folder for the pictures in which something was wrong')
    options = options.parse_args()
    import torch
    from eyes import OTHER_PLACES, Eyes, understand
    prepare(options.work)
    eyes = Eyes(options.work, options.name) if torch.cuda.is_available() else None
    called = Path(options.name).stem
    results = {}
    with multiprocessing.get_context('spawn').Pool(options.workers) as pool:
        for kind in options.kinds.split(','):
            jobs = [(options.work, kind, i, options.split, options.fonts) for i in range(options.count)]
            rows, more = [], 0
            if eyes:
                seen = ((picture, boards, eyes.look(Image.fromarray(picture))) for picture, boards in pool.imap(draw, jobs))
            else:
                seen = pool.imap(draw_and_look, [(it, options.name) for it in jobs])
            for index, (picture, boards, found) in enumerate(seen):
                new, extra = compare(boards, found, lambda looks, said, sense=kind != 'random' and not options.blunt: understand(looks, said, options.doubt, sense))
                rows += new
                more += extra
                if options.failures and (extra or not all(it['whole'] for it in new)):
                    folder = Path(options.failures)
                    folder.mkdir(parents=True, exist_ok=True)
                    Image.fromarray(picture).save(folder / f'{kind}-{index}.png')
            seen = [it for it in rows if it['found']]
            # So that other ways to make a certainty of the scores can be tried without looking again.
            looks = np.full((len(seen), 1 + len(OTHER_PLACES), 64, 14), np.nan, np.float32)
            for row, it in zip(looks, seen):
                row[:len(it['looks'])] = [squares for squares, *_ in it['looks']]
            np.savez(Path(options.work) / f'{called}-{options.split}-{kind}.npz', looks=looks,
                     said=np.float32([it['said'] for it in seen]), pieces=np.int8([it['pieces'] for it in seen]))
            results[kind] = report(kind, rows, more, options)
    (Path(options.work) / f'{called}-{options.split}.json').write_text(json.dumps(results, indent=1))
    doubts(options, [it for it in options.kinds.split(',') if it != 'nothing'])


def doubts(options, kinds):
    """What the certainty is worth, for some numbers by which the scores can be divided."""
    from eyes import understand
    print('\nDoubt: of the wrong squares, of the right ones, and of the boards with something wrong: how many seem sure')
    for doubt in (1, 1.25, 1.5, 1.75, 2, 2.5):
        wrong, right, boards = [], [], []
        for kind in kinds:
            data = np.load(Path(options.work) / f'{Path(options.name).stem}-{options.split}-{kind}.npz')
            for looks, said, pieces in zip(data['looks'], data['said'], data['pieces']):
                best, sure = understand([(it,) for it in looks if not np.isnan(it[0, 0])], said, doubt, kind != 'random')
                sure, good = sure >= 0.9, best == pieces
                wrong.append(sure[~good])
                right.append(sure[good])
                if not good.all():
                    boards.append(bool(sure.all()))
        print(f'  {doubt}: {np.concatenate(wrong).mean():.4f} {np.concatenate(right).mean():.4f} {np.mean(boards):.4f}')


def report(kind, rows, more, options):
    print(f'\n{KINDS[kind]}: {options.count} pictures, {len(rows)} boards')
    result = {'pictures': options.count, 'boards': len(rows), 'more': more}
    print(f'  found although nothing is there: {more}')
    if rows:
        seen = [it for it in rows if it['found']]
        bottoms = [it['bottom'] for it in seen if it['bottom'] is not None]
        scores = np.concatenate([it['sure'] for it in seen])
        right = np.concatenate([it['right'] for it in seen])
        result |= {
            'found': len(seen) / len(rows), 'squares': sum(it['squares'] for it in seen) / (64 * len(seen)),
            'whole': np.mean([it['whole'] for it in rows]), 'marks': np.mean([it['marks'] for it in seen]),
            'bottom': np.mean(bottoms), 'off': np.median([it['off'] for it in seen]),
            'wrong and sure': float((scores[~right] >= 0.9).mean()) if (~right).any() else 0.0,
            'right and sure': float((scores[right] >= 0.9).mean()),
            'boards that are wrong and sure': np.mean([bool((it['sure'][~it['right']] >= 0.9).any()) for it in seen]),
        }
        for key, value in list(result.items())[3:]:
            print(f'  {key}: {value:.4f}')
        mistakes = {}
        for row in seen:
            for pair in row['wrong']:
                mistakes[pair] = mistakes.get(pair, 0) + 1
        names = '.PNBRQKpnbrqk'
        print('  most mistakes:', ', '.join(f'{names[a]} as {names[b]} {count}' for (a, b), count in
                                            sorted(mistakes.items(), key=lambda it: -it[1])[:10]), flush=True)
    return {key: float(value) for key, value in result.items()}


if __name__ == '__main__':
    os.environ['OPENBLAS_NUM_THREADS'] = '1'
    main()
