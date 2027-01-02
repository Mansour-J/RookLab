"""Draws one board, as a website or a book would."""

import colorsys
import math
from dataclasses import dataclass, field

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from artwork import KINDS

# Pairs of colours for the squares that many websites and programs have.
PAIRS = [('f0d9b5', 'b58863'), ('dee3e6', '8ca2ad'), ('ffffdd', '86a666'), ('ebecd0', '739552'), ('eeeed2', '769656'),
         ('e8ebef', '7d8796'), ('f0f1f0', 'c4d8e4'), ('eae9d2', '4b7399'), ('dedfdf', '8877b7'), ('efefef', '9f90b0'),
         ('ececd7', '4d6d92'), ('e8dcb8', 'a6724b'), ('f3f3f4', '6a9b41'), ('c3c6be', '727fa2'), ('ffffff', 'd08a4e'),
         ('e5d3c4', 'b15653'), ('ffffff', 'c6c6c6'), ('dcdcdc', 'ababab'), ('f0e4c8', 'c89b66'), ('a8a8a8', '666666'),
         ('ffce9e', 'd18b47'), ('d9e4e8', '7b9eb2'), ('98b4c8', '4f7186'), ('b0a080', '705840'), ('3c4650', '232a31')]
MARKS = ['9bc700', 'ffff33', 'f6f669', 'f7ec59', '00a0ff', '5fb4e8', 'ffa500', 'ff7b5a', '66cc88', 'aaa23a', 'c8a2ff', '40c8c0']
LINES = ['15781b', '882020', '003088', 'e68f00', 'ffaa00', '4a9c5d', '4b87c7', 'e14b4b', '999999', '8a4fd0']


def colour(text):
    return tuple(int(text[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, part):
    return tuple(round(x * (1 - part) + y * part) for x, y in zip(a, b))


@dataclass
class Look:
    """How the boards of a picture look. Those on the same page look alike."""

    printed: bool
    pieces: list  # Which set each of the twelve kinds is from.
    scale: float
    drop: float
    light: tuple = (255, 255, 255)
    dark: tuple = (160, 160, 160)
    texture: int = -1
    hatch: dict = field(default_factory=dict)
    halo: float = 0
    see_through: bool = False
    bent: list = field(default_factory=list)  # See [_bend].
    waves: list = field(default_factory=list)  # See [_wave].
    feet: list = field(default_factory=list)  # See [_put_on].
    mirrored: set = field(default_factory=set)  # Those of the six kinds that look to the other side.
    thickness: int = 0
    # Colours for figures that are from a book: lines and inside of the white pieces, inside and lines of the black ones.
    paint: list = field(default_factory=list)
    shadow: float = 0
    ink: tuple = (0, 0, 0)
    paper: tuple = (255, 255, 255)
    frame: float = 0
    frame_gap: float = 0
    frame_colour: tuple = (0, 0, 0)
    grid: bool = False
    letters: str = 'none'
    letter_font: str = ''
    letter_size: float = 0.2
    upper: bool = False
    mark: str = 'fill'
    mark_colours: list = field(default_factory=list)
    mark_strength: float = 0.5
    decorated: float = 0.3


def random_light_and_dark(rng):
    hue, other = rng.random(), rng.random()
    if rng.random() < 0.6:
        other = hue + rng.uniform(-0.06, 0.06)
    light = rng.uniform(0.55, 1)
    dark = light - rng.uniform(0.1, 0.6)
    pair = [colorsys.hls_to_rgb(h % 1, max(0.08, l), rng.uniform(0, 0.6)) for h, l in ((hue, light), (other, dark))]
    return [tuple(round(x * 255) for x in it) for it in pair]


def choose_look(rng, art, printed, paper=(255, 255, 255), ink=(0, 0, 0)):
    """[rng] is a random.Random."""
    # Now and then each kind is from another set, so that the shape of a piece counts, and not the company it is in.
    mixed = rng.random() < 0.14
    # A set from a book in two colours looks like one of those on websites, and there are more shapes that way.
    painted = not printed and (mixed or rng.random() < 0.2)
    sets = art.print_sets if printed or painted else art.sets
    weights = None if printed or painted else art.set_weights
    chosen = [rng.choices(sets, weights)[0] for _ in range(6)] * 2 if mixed else [rng.choices(sets, weights)[0]] * 12
    look = Look(printed, chosen, rng.uniform(0.78, 1.02) if rng.random() < 0.8 else rng.uniform(0.62, 1.12),
                rng.uniform(-0.04, 0.04), paper=paper, ink=ink, letter_font=rng.choice(art.fonts))
    look.letter_size = rng.uniform(0.17, 0.3)
    # Shapes that no set has, so that the networks do not learn the sets by heart. What is done to a kind is the same for
    # White and Black.
    if rng.random() < 0.5:
        strength = rng.choice([0.08, 0.16, 0.24])
        look.bent = [([1 + rng.uniform(-1, 1) * strength for _ in range(5)], [rng.uniform(-1, 1) * strength / 5 for _ in range(5)],
                      rng.uniform(-0.1, 0.1)) for _ in range(6)]
    if rng.random() < 0.35:
        strength = rng.choice([0.02, 0.035, 0.05])
        look.waves = [[rng.gauss(0, strength) for _ in range(50)] for _ in range(6)]
    if (printed or painted) and rng.random() < 0.3:
        look.feet = [(rng.choice(sets), rng.choice([kind, rng.randrange(6)]), rng.uniform(0.55, 0.8)) for kind in range(6)]
    if art.split == 'train':
        # Only to learn from: what is measured stays the same, so that later networks can be compared with earlier ones.
        if not look.feet and rng.random() < 0.3:
            look.feet = [(rng.choices(sets, weights)[0], rng.choice([kind, rng.randrange(6)]), rng.uniform(0.5, 0.85)) for kind in range(6)]
        if not mixed and rng.random() < 0.15:
            look.pieces = [look.pieces[0] if rng.random() < 0.6 else rng.choices(sets, weights)[0] for _ in range(6)] * 2
        if rng.random() < 0.2:
            look.mirrored = {1} if rng.random() < 0.6 else {kind for kind in range(6) if rng.random() < 0.5}
    look.upper = rng.random() < 0.15
    if printed:
        look.scale = rng.uniform(0.75, 1.0)
        kind = rng.choices(['lines', 'grey', 'dots', 'cross'], [6, 3, 0.7, 0.5])[0]
        if art.split == 'test' and rng.random() < 0.3:
            kind = 'level'
        look.hatch = {
            'kind': kind, 'count': rng.uniform(3.5, 11), 'width': rng.uniform(0.16, 0.5),
            'angle': rng.choice([45, 135]) + rng.uniform(-6, 6) * (rng.random() < 0.3),
            'grey': rng.uniform(0.12, 0.62), 'light': rng.uniform(0, 0.1) * (rng.random() < 0.2),
            # Books from a lead type have the lines of each square on their own.
            'each': rng.random() < 0.35,
        }
        look.halo = rng.uniform(0.02, 0.07) if rng.random() < 0.6 else 0
        look.see_through = rng.random() < 0.08
        look.thickness = rng.choice([0, 0, 0, 1, 1, 2, -1])
        look.frame = rng.choices([0, rng.uniform(0.015, 0.05), rng.uniform(0.05, 0.16)], [1, 6, 2])[0]
        look.frame_gap = rng.uniform(0.03, 0.15) if rng.random() < 0.2 else 0
        look.frame_colour = ink
        look.grid = rng.random() < 0.08
        look.letters = rng.choices(['none', 'outside', 'around', 'inside'], [5, 4, 1, 0.3])[0]
        look.decorated = 0.06
        return look

    if painted:
        look.paint = _paint(rng)
        look.thickness = rng.choice([0, 0, 1, 1, 2, -1])
    how = rng.random()
    if how < 0.5:
        look.light, look.dark = (colour(it) for it in rng.choice(PAIRS))
        if rng.random() < 0.3:
            look.light, look.dark = (tuple(max(0, min(255, x + rng.randint(-18, 18))) for x in it)
                                     for it in (look.light, look.dark))
    elif how < 0.7:
        look.light, look.dark = random_light_and_dark(rng)
    else:
        look.texture = rng.choice(art.boards)
    look.shadow = rng.uniform(0.15, 0.5) if rng.random() < 0.15 else 0
    look.frame = rng.uniform(0.03, 0.6) if rng.random() < 0.25 else 0
    look.frame_colour = rng.choice([(0, 0, 0), (40, 36, 33), look.dark, mix(look.dark, (0, 0, 0), 0.4), (255, 255, 255)])
    look.grid = rng.random() < 0.05
    look.letters = rng.choices(['none', 'inside', 'inside-right', 'outside', 'around', 'every'], [3, 4, 2, 2.5, 0.7, 0.25])[0]
    look.mark = rng.choices(['fill', 'frame', 'corners', 'ring'], [10, 1.2, 0.6, 0.4])[0]
    look.mark_colours = [colour(it) for it in rng.sample(MARKS, 2)]
    if rng.random() < 0.7:
        look.mark_colours[1] = look.mark_colours[0]
    look.mark_strength = rng.uniform(0.25, 0.85)
    return look


def _paint(rng):
    hue, other = rng.random(), rng.random()

    def one(hue, low, high, grey=0.5):
        strength = 0 if rng.random() < grey else rng.uniform(0, 0.8)
        return tuple(round(x * 255) for x in colorsys.hls_to_rgb(hue, rng.uniform(low, high), strength))

    white, black = one(hue, 0.78, 1, 0.7), one(other, 0.05, 0.4, 0.7)
    white_line = one(hue, 0, 0.3) if rng.random() < 0.8 else mix(white, (0, 0, 0), rng.uniform(0.2, 0.5))
    black_line = one(other, 0.6, 1) if rng.random() < 0.5 else mix(black, (255, 255, 255), rng.uniform(0, 0.5))
    return [white_line, white, black, black_line]


@dataclass
class Drawn:
    picture: Image.Image
    box: tuple  # Where the squares are in the picture: left, top, right, bottom.
    pieces: np.ndarray  # From the top left of the picture: 0 for nothing, otherwise the place in KINDS plus one.
    marked: np.ndarray
    bottom: int  # 0 for White, 1 for Black, and -1 if nobody can tell.


def choose_position(rng, art):
    """What is on the squares from a8 to h1, the last move if there is one, and whether it is from a real game."""
    index = rng.randrange(len(art.positions))
    squares = np.array(art.positions[index])
    start, end = (int(it) for it in art.moves[index])
    kind = rng.choices(['real', 'mixed', 'any', 'few', 'empty'], art.positions_mix)[0]
    if kind == 'real':
        if start < 0 and rng.random() < 0.7:
            free, taken = np.flatnonzero(squares == 0), np.flatnonzero(squares)
            start, end = int(rng.choice(free)), int(rng.choice(taken))
        return squares, (start, end), True
    squares[:] = squares[rng.sample(range(64), 64)]
    if kind == 'any':
        share = rng.uniform(0.05, 0.7)
        squares = np.array([rng.randint(1, 12) if rng.random() < share else 0 for _ in range(64)], np.uint8)
    elif kind in ('few', 'empty'):
        squares[:] = 0
        count = 0 if kind == 'empty' else rng.randint(1, 5)
        for square in rng.sample(range(64), count):
            squares[square] = rng.randint(1, 12)
        if kind == 'few':
            a, b = rng.sample(range(64), 2)
            squares[a], squares[b] = 6, 12
    free, taken = np.flatnonzero(squares == 0), np.flatnonzero(squares)
    if len(taken) == 0 or len(free) == 0:
        return squares, (-1, -1), False
    return squares, (int(rng.choice(free)), int(rng.choice(taken))), False


def _hatching(look, size, count):
    """How dark each pixel of the dark squares is, from 0 to 1."""
    hatch = look.hatch
    if hatch['kind'] == 'grey':
        return np.full((size, size), hatch['grey'], np.float32)
    step = max(2.2, count / hatch['count'])
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    if hatch['each']:
        x, y = x % count, y % count
    angle = math.radians(0 if hatch['kind'] == 'level' else hatch['angle'])

    def lines(angle):
        along = (x * math.sin(angle) + y * math.cos(angle)) / step
        away = np.abs(along - np.floor(along) - 0.5) * step
        return np.clip(hatch['width'] * step / 2 - away + 0.5, 0, 1)

    if hatch['kind'] == 'dots':
        u, v = x / step, y / step
        away = np.hypot(u - np.floor(u) - 0.5, v - np.floor(v) - 0.5) * step
        return np.clip(hatch['width'] * step * 0.7 - away + 0.5, 0, 1)
    if hatch['kind'] == 'cross':
        return np.maximum(lines(angle), lines(angle + math.pi / 2))
    return lines(angle)


def _bend(sprite, widths, shifts, lean):
    """Makes a piece wider or narrower from its top to its bottom, and moves its parts up and down."""
    pixels = np.asarray(sprite)
    size = len(pixels)
    place = np.linspace(0, 1, size)
    knots = np.linspace(0, 1, len(widths))
    rows = np.clip((place + np.interp(place, knots, shifts) * np.sin(np.pi * place)) * (size - 1), 0, size - 1).astype(int)
    away = np.arange(size) - size / 2
    columns = away[None] / np.interp(place, knots, widths)[:, None] + lean * (place[:, None] - 0.5) * size + size / 2
    columns = np.clip(columns, 0, size - 1).astype(int)
    return Image.fromarray(pixels[rows[:, None], columns])


def _wave(sprite, away):
    """Moves everything a bit, but what is close together in about the same direction."""
    pixels = np.asarray(sprite)
    size = len(pixels)
    across, down = (np.asarray(Image.fromarray(np.float32(it).reshape(5, 5)).resize((size, size), Image.BICUBIC))
                    for it in (away[:25], away[25:]))
    y, x = np.mgrid[0:size, 0:size]
    rows, columns = (np.clip(at + shift * size, 0, size - 1).astype(int) for at, shift in ((y, down), (x, across)))
    return Image.fromarray(pixels[rows, columns])


def _put_on(sprite, other, seam):
    """The head of one piece on the foot of another one."""
    upper, lower = np.array(sprite), np.asarray(other)
    size = len(upper)
    row = int(size * seam)

    def sides(pixels):
        solid = np.flatnonzero(pixels[row, :, 3] > 128)
        return (solid[0], solid[-1] + 1) if len(solid) > size * 0.08 else None

    here, there = sides(upper), sides(lower)
    if here is None or there is None:
        return sprite
    columns = (np.arange(size) - here[0]) / (here[1] - here[0]) * (there[1] - there[0]) + there[0]
    foot = lower[row:, np.clip(columns, 0, size - 1).astype(int)]
    if foot[:, [0, -1], 3].any():
        # It would be wider than the square.
        return sprite
    upper[row:] = foot
    return Image.fromarray(upper)


def _piece(rng, art, look, kind, s, cache):
    """The picture of a piece for a square with [s] pixels, and how far from the corner of the square it goes."""
    if kind not in cache:
        size = max(4, round(s * look.scale))
        figure = look.printed or bool(look.paint)
        sprite = art.sprite(look.pieces[kind], kind, figure)
        if look.feet:
            other, foot, seam = look.feet[kind % 6]
            sprite = _put_on(sprite, art.sprite(other, kind // 6 * 6 + foot, figure), seam)
        if kind % 6 in look.mirrored:
            sprite = sprite.transpose(Image.FLIP_LEFT_RIGHT)
        if look.bent:
            sprite = _bend(sprite, *look.bent[kind % 6])
        if look.waves:
            sprite = _wave(sprite, look.waves[kind % 6])
        sprite = sprite.resize((size, size), Image.BILINEAR if size > 100 else Image.LANCZOS)
        if figure:
            grey, alpha = sprite.getchannel('R'), sprite.getchannel('A')
            if look.thickness and size > 26:
                change = ImageFilter.MinFilter(3) if look.thickness > 0 else ImageFilter.MaxFilter(3)
                changed = grey.filter(change)
                grey = changed if abs(look.thickness) == 2 else ImageChops.blend(grey, changed, 0.5)
            if look.paint:
                low, high = look.paint[:2] if kind < 6 else look.paint[2:]
                parts = [grey.point([round(a + (b - a) * v / 255) for v in range(256)]) for a, b in zip(low, high)]
                sprite = Image.merge('RGBA', (*parts, alpha))
            else:
                sprite = Image.merge('LA', (grey, alpha))
        cache[kind] = sprite
    return cache[kind]


def draw_board(rng, art, look, s, position=None):
    """Draws a board with [s] pixels for each square, and what belongs to it around."""
    squares, (start, end), real = position or choose_position(rng, art)
    black_below = rng.random() < (0.08 if look.printed else 0.35)
    marked = np.zeros(64, bool)
    marks = []
    if not look.printed and start >= 0 and rng.random() < 0.65:
        marks += [(start, 0), (end, 0)]
        marked[[start, end]] = True
    if not look.printed and rng.random() < 0.1:
        for square in rng.sample(range(64), rng.choice([1, 1, 1, 2, 3])):
            if not marked[square]:
                marks.append((square, 1))
                marked[square] = True
    if black_below:
        squares, marked = squares[::-1], marked[::-1]
        marks = [(63 - square, kind) for square, kind in marks]
    size = 8 * s
    chequered = np.indices((8, 8)).sum(0) % 2 == 1

    if look.printed:
        grey = np.zeros((size, size), np.float32) + look.hatch['light']
        dark = np.asarray(Image.fromarray(np.uint8(chequered) * 255).resize((size, size), Image.NEAREST)) > 0
        np.copyto(grey, _hatching(look, size, s), where=dark)
        board = Image.fromarray(np.uint8(255 - grey * 255))
    else:
        if look.texture >= 0:
            board = Image.fromarray(np.asarray(art.textures[look.texture])).resize((size, size), Image.BILINEAR)
        else:
            cells = np.where(chequered[..., None], np.uint8(look.dark), np.uint8(look.light))
            board = Image.fromarray(np.uint8(cells)).resize((size, size), Image.NEAREST)
        _draw_marks(board, look, marks, s)
    draw = ImageDraw.Draw(board)
    line = 0 if look.printed else look.frame_colour
    if look.grid:
        width = max(1, round(s / 40))
        for i in range(1, 8):
            draw.line([(i * s, 0), (i * s, size)], line, width)
            draw.line([(0, i * s), (size, i * s)], line, width)

    decorated = rng.random() < look.decorated
    if decorated and not look.printed and rng.random() < 0.3:
        _draw_check(rng, board, squares, s)
    if look.letters.startswith('inside') or look.letters == 'every':
        _write_inside(draw, art, look, s, black_below)

    # The pieces.
    cache = {}
    first = (s - round(s * look.scale)) // 2
    for place in np.flatnonzero(squares):
        sprite = _piece(rng, art, look, int(squares[place]) - 1, s, cache)
        x, y = place % 8 * s + first, place // 8 * s + first + round(look.drop * s)
        alpha = sprite.getchannel('A')
        if look.halo and chequered[place // 8, place % 8]:
            wide = 2 * max(1, round(look.halo * s)) + 1
            key = ('halo', int(squares[place]))
            if key not in cache:
                larger = Image.new('L', (alpha.width + 2 * wide, alpha.height + 2 * wide))
                larger.paste(alpha, (wide, wide))
                cache[key] = larger.filter(ImageFilter.MaxFilter(wide))
            board.paste(255, (x - wide, y - wide), cache[key])
        if look.printed and look.see_through and squares[place] <= 6:
            area = board.crop((x, y, x + sprite.width, y + sprite.height))
            white = Image.new('L', sprite.size, 255)
            white.paste(sprite.getchannel('L'), (0, 0), alpha)
            board.paste(ImageChops.multiply(area, white), (x, y))
            continue
        if look.shadow:
            soft = alpha.filter(ImageFilter.GaussianBlur(max(0.6, s / 25))).point(lambda v: int(v * look.shadow))
            board.paste((0, 0, 0), (x + max(1, s // 30), y + max(1, s // 18)), soft)
        board.paste(sprite if not look.printed else sprite.getchannel('L'), (x, y), alpha)

    if decorated:
        _decorate(rng, board, look, squares, s)

    picture, box = _around(rng, art, look, board, s, black_below)
    knows = real or look.letters != 'none'
    return Drawn(picture, box, np.array(squares), np.array(marked), int(black_below) if knows else -1)


def _draw_marks(board, look, marks, s):
    for square, kind in marks:
        x, y = square % 8 * s, square // 8 * s
        paint = look.mark_colours[kind]
        if look.mark == 'fill':
            mask = Image.new('L', (s, s), round(255 * look.mark_strength))
        else:
            mask = Image.new('L', (s, s))
            draw = ImageDraw.Draw(mask)
            strong = round(255 * min(1, look.mark_strength + 0.3))
            width = max(2, round(s * 0.09))
            if look.mark == 'frame':
                draw.rectangle((0, 0, s - 1, s - 1), outline=strong, width=width)
            elif look.mark == 'ring':
                draw.ellipse((1, 1, s - 2, s - 2), outline=strong, width=width)
            else:
                draw.rectangle((0, 0, s, s), fill=strong)
                draw.ellipse((-s * 0.12, -s * 0.12, s * 1.12, s * 1.12), fill=0)
        board.paste(paint, (x, y), mask)


def _draw_check(rng, board, squares, s):
    kings = np.flatnonzero((squares == 6) | (squares == 12))
    if len(kings) == 0:
        return
    place = int(rng.choice(kings))
    y, x = np.mgrid[0:s, 0:s] / (s / 2) - 1
    glow = np.clip(1.25 - np.hypot(x, y) * 1.1, 0, 1)
    board.paste((rng.randint(200, 255), 0, 0), (place % 8 * s, place // 8 * s), Image.fromarray(np.uint8(glow * 255)))


def _names(black_below):
    files, ranks = 'abcdefgh', '87654321'
    return (files[::-1], ranks[::-1]) if black_below else (files, ranks)


def _write_inside(draw, art, look, s, black_below):
    files, ranks = _names(black_below)
    font = art.font(look.letter_font, s * look.letter_size)
    edge = max(1, s // 22)

    def ink(row, column):
        if look.printed:
            return 0
        return look.light if (row + column) % 2 else look.dark

    for i in range(8):
        column = 7 if look.letters == 'inside-right' else 0
        name = files[i].upper() if look.upper else files[i]
        if look.letters == 'every':
            for row in range(8):
                draw.text((i * s + edge, row * s + edge), name + ranks[row], ink(row, i), font, 'la')
            continue
        if look.letters == 'inside-right':
            draw.text((8 * s - edge, i * s + edge), ranks[i], ink(i, 7), font, 'ra')
            draw.text((i * s + edge, 8 * s - edge), name, ink(7, i), font, 'ld')
        else:
            draw.text((edge, i * s + edge), ranks[i], ink(i, column), font, 'la')
            draw.text(((i + 1) * s - edge, 8 * s - edge), name, ink(7, i), font, 'rd')


def _decorate(rng, board, look, squares, s):
    """Arrows, circles, and dots where a piece can go."""
    grey = board.mode == 'L'
    fill = (lambda paint: 0 if grey else paint)
    if not grey and rng.random() < 0.35:
        paint, mask = (rng.choice([(20, 85, 30), (0, 0, 0), (60, 60, 60), (70, 110, 200)])), Image.new('L', board.size)
        draw = ImageDraw.Draw(mask)
        for place in rng.sample(range(64), rng.randint(2, 14)):
            x, y = (place % 8 + 0.5) * s, (place // 8 + 0.5) * s
            if squares[place]:
                r = s * 0.48
                draw.ellipse((x - r, y - r, x + r, y + r), outline=110, width=max(2, round(s * 0.08)))
            else:
                r = s * rng.choice([0.13, 0.17])
                draw.ellipse((x - r, y - r, x + r, y + r), fill=110)
        board.paste(paint, (0, 0), mask)
    if rng.random() < 0.7:
        double = 2 if s < 50 else 1
        for _ in range(rng.choice([1, 1, 2, 3, 5])):
            mask = Image.new('L', (board.width * double, board.height * double))
            draw = ImageDraw.Draw(mask)
            unit = s * double
            strength = rng.randint(140, 255) if not grey else 255
            a, b = rng.sample(range(64), 2)
            (x1, y1), (x2, y2) = (((it % 8 + 0.5) * unit, (it // 8 + 0.5) * unit) for it in (a, b))
            width = unit * (rng.uniform(0.04, 0.08) if grey else rng.uniform(0.08, 0.26))
            if rng.random() < 0.3:
                r = unit * 0.46
                draw.ellipse((x1 - r, y1 - r, x1 + r, y1 + r), outline=strength, width=max(1, round(width * 0.6)))
            else:
                length = math.hypot(x2 - x1, y2 - y1)
                ux, uy = (x2 - x1) / length, (y2 - y1) / length
                head = width * rng.uniform(2, 3)
                x3, y3 = x2 - ux * head, y2 - uy * head
                draw.line((x1, y1, x3, y3), strength, max(1, round(width)))
                half = head * rng.uniform(0.45, 0.65)
                draw.polygon([(x2, y2), (x3 - uy * half, y3 + ux * half), (x3 + uy * half, y3 - ux * half)], strength)
            if double > 1:
                mask = mask.resize(board.size, Image.BOX)
            board.paste(fill(colour(rng.choice(LINES))), (0, 0), mask)


def _around(rng, art, look, board, s, black_below):
    """The frame, and the letters and numbers outside."""
    size = board.width
    gap = round(look.frame_gap * s)
    frame = max(1, round(look.frame * s)) if look.frame else 0
    written = look.letters in ('outside', 'around')
    font = art.font(look.letter_font, s * look.letter_size * (1.5 if look.printed else 1.25)) if written else None
    # Wide frames have the letters on them, as boards of wood do.
    on_frame = written and look.frame > 0.3
    if on_frame:
        frame = max(frame, round(s * 0.5))
    room = round(s * 0.62) if written and not on_frame else 0
    edge = gap + frame + room
    total = size + 2 * edge
    paper, ink = (255, 0) if look.printed else (look.paper, look.frame_colour)
    picture = Image.new(board.mode, (total, total), paper)
    draw = ImageDraw.Draw(picture)
    if frame:
        draw.rectangle((room, room, total - room - 1, total - room - 1), fill=ink)
        if gap:
            draw.rectangle((room + frame, room + frame, total - room - frame - 1, total - room - frame - 1), fill=paper)
    picture.paste(board, (edge, edge))
    if written:
        files, ranks = _names(black_below)
        if on_frame:
            paint = (235, 225, 205) if sum(look.frame_colour) < 380 else (20, 20, 20)
        else:
            paint = 0 if look.printed else ((30, 30, 30) if sum(look.paper) > 380 else (210, 210, 210))
        out = edge - (frame / 2 if on_frame else gap + frame + s * 0.3)
        for i in range(8):
            middle = edge + (i + 0.5) * s
            name = files[i].upper() if look.upper else files[i]
            draw.text((out, middle), ranks[i], paint, font, 'mm')
            draw.text((middle, total - out), name, paint, font, 'mm')
            if look.letters == 'around':
                draw.text((total - out, middle), ranks[i], paint, font, 'mm')
                draw.text((middle, out), name, paint, font, 'mm')
    if look.printed:
        # Ink on paper.
        scale = np.arange(256)[:, None] / 255
        table = np.uint8(np.float32(look.paper) * scale + np.float32(look.ink) * (1 - scale))
        picture = Image.merge('RGB', [picture.point(table[:, i].tolist()) for i in range(3)])
    return picture, (edge, edge, edge + size, edge + size)


if __name__ == '__main__':
    import random
    import sys
    import time
    from artwork import Artwork
    art = Artwork(sys.argv[1], sys.argv[3] if len(sys.argv) > 3 else 'train')
    rng = random.Random(5)
    sheet = Image.new('RGB', (6 * 330, 4 * 330), 'grey')
    spent = time.time()
    for i in range(24):
        drawn = draw_board(rng, art, choose_look(rng, art, i % 4 == 1), rng.randint(26, 34))
        sheet.paste(drawn.picture, (i % 6 * 330, i // 6 * 330))
    print((time.time() - spent) / 24)
    sheet.save(sys.argv[2])
