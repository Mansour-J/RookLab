"""What the pictures are drawn from: the pieces, boards, positions and texts that are in the repository.

Everything is divided into what the networks learn from ("train"), what is only for choosing among them and for finding
out how sure they may be ("tune"), and what they never see until they are measured ("test"). Whole families of pieces
belong to one of these: the variants of a set in other colours have the same shapes.
"""

import functools
import json
import random
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPOSITORY = Path(__file__).resolve().parents[2]

# In this order everywhere, also in lib/scanner. Nothing is 0.
KINDS = [side + role for side in 'wb' for role in 'PNBRQK']
SPRITE = 128
TEXTURE = 512

TEST_FAMILIES = {'governor', 'tatiana', 'maestro', 'kosal', 'fresca', 'trendy'}
TUNE_FAMILIES = {'gioco', 'alfarishy', 'dubrovny'}
# All the same from above, so that nobody can read them.
LEFT_OUT = {'checkers'}
# Few people play with these, and what they look like should not disturb the others.
RARE = {'shapes': 0.15, 'anarchy': 0.3, 'symmetric': 0.4, 'horsey': 0.4, 'spatial': 0.5, 'letters': 0.4, 'qootee': 0.5,
        'pixel': 0.6, 'echiquier': 0.7}
# These become figures in one colour, as in a book.
PRINTED = {'cburnett', 'merida', 'alfarishy', 'chessnut', 'saakyan', 'icpieces', 'icon54', 'echiquier', 'caliente',
           'california', 'cardinal', 'celtic', 'fantasy', 'dubrovny', 'libra', 'vecon', 'staunty', 'monarchy', 'gioco',
           'dmuysi', 'spatial', 'pirouetti', 'qootee', 'symmetric', 'horsey',
           'governor', 'tatiana', 'maestro', 'kosal', 'fresca', 'trendy'}

TEST_BOARDS = {'wood03', 'wood09', 'leather01', 'clouds_bermuda', 'grass02', 'halloween2', 'chessception-green-dark'}

# Names of files, with which the texts around the boards are written if the computer has them.
TEST_FONTS = {'georgia', 'pala', 'trebuc', 'constan', 'P052', 'C059', 'URWBookman'}
FONTS = ['times', 'timesbd', 'timesi', 'arial', 'arialbd', 'calibri', 'calibrib', 'cambriab', 'verdana', 'segoeui',
         'segoeuib', 'tahoma', 'consola', 'cour', 'corbel', 'candara', 'sylfaen', 'bahnschrift', 'georgia', 'georgiab',
         'pala', 'palab', 'trebuc', 'trebucbd', 'constan', 'constanb',
         # What Linux has instead.
         'LiberationSerif-Regular', 'LiberationSerif-Bold', 'LiberationSerif-Italic', 'LiberationSans-Regular',
         'LiberationSans-Bold', 'LiberationSansNarrow-Regular', 'LiberationMono-Regular', 'DejaVuSans', 'DejaVuSerif',
         'Ubuntu-R', 'Loma', 'P052-Roman', 'P052-Bold', 'C059-Roman', 'C059-Bold', 'URWBookman-Light', 'URWBookman-Demi']
FONT_FOLDERS = ['C:/Windows/Fonts', '/usr/share/fonts']


SIZES = [6, 7, 8, 9, 10, 11, 12, 14, 16, 18, 21, 24, 28, 34]


def find_fonts(names, folders=None):
    """Where the fonts with these names of files are, as far as the computer has them."""
    files = {it.stem: it for folder in folders or FONT_FOLDERS for it in sorted(Path(folder).rglob('*.[ot]t[fc]'))}
    return [files[it] for it in names if it in files]


def _is_test_font(path):
    return any(Path(path).stem.startswith(it) for it in TEST_FONTS)


def family_of(name):
    return name.removeprefix('cg-').split('_')[0]


def split_of(name):
    family = family_of(name)
    return 'test' if family in TEST_FAMILIES else 'tune' if family in TUNE_FAMILIES else 'train'


class Artwork:
    """Opens what [prepare] has written. The files are mapped into memory, so that all workers share them."""

    def __init__(self, work, split='train'):
        work = Path(work) / 'artwork'
        names = json.loads((work / 'names.json').read_text())
        self.split = split
        # How often a position is from a real game, one with its pieces elsewhere, anything at all, a few pieces, nothing.
        self.positions_mix = [55, 13, 17, 13, 2]
        self.sprites = np.load(work / 'sprites.npy', mmap_mode='r')
        self.prints = np.load(work / 'prints.npy', mmap_mode='r')
        self.textures = np.load(work / 'textures.npy', mmap_mode='r')
        self.backgrounds = np.load(work / 'backgrounds.npy', mmap_mode='r')
        self.positions = np.load(work / 'positions.npy', mmap_mode='r')
        self.moves = np.load(work / 'moves.npy', mmap_mode='r')
        self.words = names['words']
        self.sets = [i for i, name in enumerate(names['sets']) if split_of(name) == split]
        weights = [RARE.get(family_of(names['sets'][i]), 1) / sum(
            family_of(names['sets'][j]) == family_of(names['sets'][i]) for j in self.sets) ** 0.5 for i in self.sets]
        self.set_weights = weights
        self.print_sets = [i for i, name in enumerate(names['prints']) if split_of(name) == split]
        is_test = split == 'test'
        self.boards = [i for i, name in enumerate(names['textures']) if (name in TEST_BOARDS) == is_test]
        self.letters = np.load(work / 'letters.npy', mmap_mode='r')
        self._lines = names['lines']
        self.fonts = [it for it in self._lines if _is_test_font(it) == is_test] or list(self._lines)

    @functools.lru_cache(maxsize=400)
    def font(self, path, size):
        return ImageFont.truetype(path, max(5, int(size)))

    def lines(self, path, size):
        """Long lines of text in about this size: where each begins in [letters], its width and height, and where its
        words end. Drawing text is slow, so that was done before."""
        size = min(SIZES, key=lambda it: abs(it - size))
        return self._lines[path][str(size)], size

    def sprite(self, index, kind, printed=False):
        """A piece as a picture with transparency. [kind] is the one in KINDS."""
        return Image.fromarray(np.asarray((self.prints if printed else self.sprites)[index, kind]))


def _sets():
    sets = {}
    for folder in sorted((REPOSITORY / 'third_party/chessground/assets/piece_sets').iterdir()):
        sets[f'cg-{folder.name}'] = {kind: folder / '4.0x' / f'{kind}.webp' for kind in KINDS}
    for path in sorted((REPOSITORY / 'assets/pieces').glob('*.webp')):
        name, kind = re.fullmatch(r'(.+)_([wb][KQRBNP])', path.stem).groups()
        sets.setdefault(name, {})[kind] = path
    return {name: paths for name, paths in sets.items() if family_of(name) not in LEFT_OUT}


def _smoothstep(x, low, high):
    x = np.clip((x - low) / (high - low), 0, 1)
    return x * x * (3 - 2 * x)


def _printed(sprite, is_white):
    """Turns a piece into black lines on white paper, as a book has it. White pieces without an outline get one."""
    pixels = np.asarray(sprite, np.float32) / 255
    alpha = pixels[..., 3]
    light = pixels[..., :3] @ np.float32([0.3, 0.59, 0.11])
    inside = light[alpha > 0.9]
    if inside.size < 50:
        return sprite
    low, high = np.percentile(inside, [2, 98])
    if is_white:
        has_outline = low < 0.4 and high - low > 0.3
        ink = _smoothstep(light, low + (high - low) * 0.25, low + (high - low) * 0.65) if has_outline else np.ones_like(light)
        if not has_outline:
            solid = Image.fromarray((alpha * 255).astype(np.uint8))
            inner = np.asarray(solid.filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(0.8))) / 255
            # The lines inside come from wherever the piece is darker than most of it.
            ink = np.minimum(inner, _smoothstep(light, high * 0.72, high * 0.88))
    else:
        # Light lines inside stay, if the set has any.
        ink = _smoothstep(light, 0.45, 0.75) if high > 0.6 else np.zeros_like(light)
    grey = (ink * 255).astype(np.uint8)
    return Image.fromarray(np.dstack([grey, grey, grey, (alpha * 255).astype(np.uint8)]))


def _parse(board):
    """The board of a FEN as 64 numbers from a8 to h1."""
    squares = []
    for letter in board.replace('/', ''):
        if letter.isdigit():
            squares += [0] * int(letter)
        else:
            squares.append(1 + KINDS.index(('w' if letter.isupper() else 'b') + letter.upper()))
    return squares


def _square(name):
    return (8 - int(name[1])) * 8 + 'abcdefgh'.index(name[0])


def _after(squares, move):
    """Plays a move such as e2e4, well enough for a picture."""
    squares = list(squares)
    start, end = _square(move[:2]), _square(move[2:4])
    piece = squares[start]
    squares[start] = 0
    if piece in (1, 7) and start % 8 != end % 8 and not squares[end]:
        squares[start // 8 * 8 + end % 8] = 0
    squares[end] = piece if len(move) < 5 else piece - 1 + 1 + 'pnbrqk'.index(move[4])
    if piece in (6, 12) and abs(start - end) == 2:
        rook = start // 8 * 8 + (7 if end > start else 0)
        squares[(start + end) // 2], squares[rook] = squares[rook], 0
    return squares, start, end


def _write_lines(words, folders, work):
    """Lines of text in all fonts and sizes, one after the other in a file."""
    paths = find_fonts(FONTS, folders) + [REPOSITORY / 'assets/fonts/AtkinsonHyperlegibleNext-Variable.ttf']
    chance, lines, parts, at = random.Random(2), {}, [], 0
    for path in paths:
        lines[str(path)] = {}
        for size in SIZES:
            font, found = ImageFont.truetype(str(path), size), []
            for _ in range(18):
                start, x, text, ends = chance.randrange(len(words) - 200), 0, '', []
                for word in words[start:start + 200]:
                    x += font.getlength(word + ' ')
                    if x > 1000:
                        break
                    text += word + ' '
                    ends.append(int(x))
                strip = Image.new('L', (ends[-1] + 2, int(size * 1.3) + 1))
                ImageDraw.Draw(strip).text((0, 0), text, 255, font)
                parts.append(np.asarray(strip).ravel())
                found.append((at, *strip.size, ends))
                at += strip.width * strip.height
            lines[str(path)][size] = found
    np.save(work / 'letters.npy', np.concatenate(parts))
    return lines


def prepare(work, fonts=None):
    """Writes everything that the drawing needs to the folder [work], once. The texts are in the fonts of the computer
    that are in the folders [fonts], and in that of the app."""
    work = Path(work) / 'artwork'
    if (work / 'names.json').exists():
        return
    work.mkdir(parents=True, exist_ok=True)
    sets = _sets()
    sprites = np.zeros((len(sets), 12, SPRITE, SPRITE, 4), np.uint8)
    prints, print_names = [], []
    for i, (name, paths) in enumerate(sets.items()):
        pieces = [Image.open(paths[kind]).convert('RGBA').resize((SPRITE, SPRITE), Image.LANCZOS) for kind in KINDS]
        sprites[i] = [np.asarray(piece) for piece in pieces]
        family = family_of(name)
        if family in PRINTED and family not in {family_of(it) for it in print_names}:
            print_names.append(name)
            prints.append([np.asarray(_printed(piece, j < 6)) for j, piece in enumerate(pieces)])
    np.save(work / 'sprites.npy', sprites)
    np.save(work / 'prints.npy', np.uint8(prints))

    textures, texture_names, backgrounds = [], [], []
    for path in sorted((REPOSITORY / 'assets/boards').glob('*.webp')):
        picture = Image.open(path).convert('RGBA')
        flat = Image.new('RGBA', picture.size, 'white')
        pixels = np.asarray(Image.alpha_composite(flat, picture).convert('RGB').resize((TEXTURE, TEXTURE), Image.BOX))
        cells = pixels.reshape(8, TEXTURE // 8, 8, TEXTURE // 8, 3).mean((1, 3, 4))
        dark = np.indices((8, 8)).sum(0) % 2 == 1
        if cells[~dark].mean() - cells[dark].mean() > 5:
            textures.append(pixels)
            texture_names.append(path.stem)
        elif cells.std() > 0.5:
            backgrounds.append(pixels)
    np.save(work / 'textures.npy', np.uint8(textures))
    np.save(work / 'backgrounds.npy', np.uint8(backgrounds))

    # Two things are kept of each position: what is on the squares, and the move that led to it, if it is known.
    chance = random.Random(1)
    positions, moves = [], []
    book = (REPOSITORY / 'assets/training/book.txt').read_text('utf-8').splitlines()
    for line in chance.sample(book, 20000):
        positions.append(_parse(line.split(' ')[0]))
        moves.append((-1, -1))
    for line in (REPOSITORY / 'assets/training/puzzles.csv').read_text('utf-8').splitlines():
        parts = line.split(',')
        squares = _parse(parts[2].split(' ')[0])
        for move in parts[3].split(' '):
            squares, start, end = _after(squares, move)
            positions.append(squares)
            moves.append((start, end))
    np.save(work / 'positions.npy', np.uint8(positions))
    np.save(work / 'moves.npy', np.int8(moves))

    text = ' '.join((REPOSITORY / name).read_text('utf-8') for name in ['README.md', 'ARCHITECTURE.md', 'docs/research.md'])
    words = re.findall(r"[A-Za-z][a-z']{1,12}[,.]?", text)
    lines = (REPOSITORY / 'assets/training/openings.tsv').read_text('utf-8').splitlines()
    for line in chance.sample(lines, 1500):
        for number, move in enumerate(line.split('\t')[-1].split(' ')):
            words.append(f'{number // 2 + 1}.{move}' if number % 2 == 0 else move)
    chance.shuffle(words)
    (work / 'names.json').write_text(json.dumps({
        'sets': list(sets), 'prints': print_names, 'textures': texture_names, 'words': words[:12000],
        'lines': _write_lines(words, fonts, work),
    }))
    print(f'{len(sets)} sets, {len(prints)} as in books, {len(textures)} boards, {len(backgrounds)} backgrounds, '
          f'{len(positions)} positions, {len(words)} words')


if __name__ == '__main__':
    import sys
    prepare(sys.argv[1])
