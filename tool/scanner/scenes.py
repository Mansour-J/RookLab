"""Draws whole pictures: websites, apps, pages of books, photos of them, and pictures without any board."""

import io
import math
from dataclasses import dataclass, field

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from artwork import KINDS
from boards import MARKS, PAIRS, choose_look, colour, draw_board, mix, random_light_and_dark


@dataclass
class Board:
    corners: np.ndarray  # Four times x and y: top left, top right, bottom right and bottom left as it is printed.
    pieces: np.ndarray = None  # None if it only looks a bit like a board.
    marked: np.ndarray = None
    bottom: int = -1


@dataclass
class Scene:
    picture: Image.Image
    boards: list
    # Places that nobody should learn anything from, such as half a board: left, top, right, bottom.
    unclear: list
    # What only looks like a board. [_visible] takes these out of the boards.
    others: list = field(default_factory=list)


def grey_noise(rng, width, height, roughness=3):
    """Soft clouds from 0 to 1."""
    chance = np.random.default_rng(rng.getrandbits(32))
    total = np.zeros((height, width), np.float32)
    for level in range(roughness):
        cells = 2 ** (level + 1) + 1
        small = Image.fromarray(chance.random((cells, cells), np.float32))
        total += np.asarray(small.resize((width, height), Image.BICUBIC)) / 2 ** level
    low, high = total.min(), total.max()
    return (total - low) / (high - low + 1e-6)


# Texts.

def words(rng, art, count):
    start = rng.randrange(len(art.words) - count)
    return ' '.join(art.words[start:start + count])


def write_lines(rng, art, picture, box, size, paint, path=None, gap=1.35):
    """Fills a part of the picture with text."""
    left, top, right, bottom = box
    strips, size = art.lines(path or rng.choice(art.fonts), size)
    y = top
    while y + size < bottom:
        start, width, height, ends = rng.choice(strips)
        fits = [it for it in ends if it <= right - left]
        if fits:
            # The last line of a paragraph is shorter.
            last = rng.random() < 0.12
            end = rng.choice(fits) if last else fits[-1]
            pixels = art.letters[start:start + width * height].reshape(height, width)[:, :end]
            picture.paste(paint, (round(left), round(y)), Image.fromarray(np.ascontiguousarray(pixels)))
            if last:
                y += size * 0.3
        y += size * gap


# Things that look a bit like a board.

def draw_distractor(rng, art, picture, box, paint, paper, boards):
    left, top, right, bottom = (int(it) for it in box)
    width, height = right - left, bottom - top
    if width < 20 or height < 20:
        return

    def remember(left, top, side):
        boards.append(Board(np.float64([(left, top), (left + side, top), (left + side, top + side), (left, top + side)])))

    draw = ImageDraw.Draw(picture)
    kind = rng.choice(['table', 'crossword', 'squares', 'keys', 'calendar', 'chart', 'code', 'icons', 'piano', 'tiles',
                       'pieces', 'texture'])
    if kind in ('table', 'calendar', 'keys'):
        columns = 7 if kind == 'calendar' else rng.randint(2, 12)
        rows = rng.randint(3, 12)
        a, b = width / columns, height / rows
        if min(a, b) < 4:
            return
        size = max(6, min(b * 0.5, a * 0.35))
        font = art.font(rng.choice(art.fonts), size)
        shade = mix(paper, paint, rng.uniform(0.05, 0.3))
        striped = rng.random() < 0.4
        for row in range(rows):
            for column in range(columns):
                x, y = left + column * a, top + row * b
                space = 0 if kind != 'keys' else min(a, b) * 0.06
                area = (x + space, y + space, x + a - space, y + b - space)
                if kind == 'keys':
                    draw.rounded_rectangle(area, min(a, b) * 0.12, fill=shade, outline=paint if rng.random() < 0.3 else None)
                else:
                    draw.rectangle(area, fill=shade if striped and row % 2 else None, outline=paint)
                text = str(row * columns + column + 1) if kind == 'calendar' else rng.choice(
                    [str(rng.randint(0, 9999)), rng.choice(art.words), rng.choice('QWERTYUIOPASDFGHJKLZXCVBNM')])
                draw.text((x + a / 2, y + b / 2), text[:max(1, int(a / size * 1.7))], paint, font, 'mm')
    elif kind in ('crossword', 'squares', 'tiles', 'code'):
        # Any number of squares but eight times eight. A board with more or less is none.
        cells = rng.choice([(5, 5), (6, 6), (9, 9), (10, 10), (12, 12), (4, 4), (15, 15), (10, 6), (12, 7), (3, 8), (20, 20)])
        if kind == 'tiles':
            cells = (rng.randint(10, 24), rng.randint(10, 24))
        if kind == 'code':
            cells = (rng.choice([21, 25, 29]),) * 2
        columns, rows = cells
        side = min(width / columns, height / rows)
        if side < 2:
            return
        chance = np.random.default_rng(rng.getrandbits(32))
        if kind in ('squares', 'tiles'):
            on = np.indices((rows, columns)).sum(0) % 2 == 1
        else:
            on = chance.random((rows, columns)) < rng.uniform(0.15, 0.5)
        light, dark = (paper, paint) if rng.random() < 0.5 else random_light_and_dark(rng)
        cells = Image.fromarray(np.where(on[..., None], np.uint8(dark), np.uint8(light)))
        area = (int(side * columns), int(side * rows))
        picture.paste(cells.resize(area, Image.NEAREST), (left, top))
        if kind == 'crossword':
            for i in range(columns + 1):
                draw.line((left + i * side, top, left + i * side, top + area[1]), paint)
            for i in range(rows + 1):
                draw.line((left, top + i * side, left + area[0], top + i * side), paint)
            font = art.font(art.fonts[0], side * (0.6 if rng.random() < 0.5 else 0.3))
            for row, column in np.argwhere(~on):
                if rng.random() < 0.5:
                    draw.text((left + (column + 0.5) * side, top + (row + 0.5) * side), rng.choice('ABCDEGIKLMNORST12345'),
                              paint, font, 'mm')
        if columns >= 8 and rows >= 8:
            # Eight times eight of them are still no board, if there are more around.
            remember(left + side * rng.randint(0, columns - 8), top + side * rng.randint(0, rows - 8), side * 8)
        else:
            remember(left, top, side * min(columns, rows))
        return
    elif kind == 'chart':
        count = rng.randint(4, 16)
        bar = width / count
        for i in range(count):
            tall = height * rng.uniform(0.1, 1)
            draw.rectangle((left + i * bar, bottom - tall, left + (i + 0.7) * bar, bottom), fill=colour(rng.choice(MARKS)))
    elif kind == 'icons':
        side = rng.uniform(18, 60)
        for y in np.arange(top, bottom - side, side * 1.4):
            for x in np.arange(left, right - side, side * 1.4):
                area = (x, y, x + side, y + side)
                fill = colour(rng.choice(MARKS))
                rng.choice([draw.ellipse, draw.rectangle])(area, fill=fill)
                draw.text((x + side / 2, y + side / 2), rng.choice('abcKQRNB+=x%'), paint, art.font(art.fonts[0], side * 0.6), 'mm')
    elif kind == 'piano':
        keys = rng.randint(8, 22)
        side = width / keys
        draw.rectangle(box, fill=(255, 255, 255), outline=(0, 0, 0))
        for i in range(keys):
            draw.line((left + i * side, top, left + i * side, bottom), (0, 0, 0))
            if i % 7 not in (2, 6):
                draw.rectangle((left + (i + 0.7) * side, top, left + (i + 1.3) * side, top + height * 0.6), fill=(0, 0, 0))
    elif kind == 'pieces':
        # A few pieces without a board, as in the text, or what was captured.
        side = max(8, min(height, rng.uniform(12, 60)))
        pieces, x = rng.choice(art.sets), left
        while x + side < right:
            sprite = art.sprite(pieces, rng.randrange(12)).resize((int(side), int(side)))
            picture.paste(sprite, (int(x), top), sprite)
            x += side * rng.uniform(0.6, 1.2)
    else:
        texture = Image.fromarray(np.asarray(art.backgrounds[rng.randrange(len(art.backgrounds))]))
        picture.paste(texture.resize((width, height)), (left, top))
    side = min(width, height) * rng.uniform(0.7, 1)
    remember(left + rng.uniform(0, width - side), top + rng.uniform(0, height - side), side)


def _paste_board(rng, art, picture, look, s, x, y, boards, position=None, center=False):
    """Draws a board with its top left at x and y, or its middle there. Gives back the place that it takes."""
    drawn = draw_board(rng, art, look, s, position)
    if center:
        x, y = x - drawn.picture.width // 2, y - drawn.picture.height // 2
    picture.paste(drawn.picture, (int(x), int(y)))
    left, top, right, bottom = drawn.box
    corners = np.float64([(left, top), (right, top), (right, bottom), (left, bottom)]) + (int(x), int(y))
    boards.append(Board(corners, drawn.pieces, drawn.marked, drawn.bottom))
    return int(x), int(y), int(x) + drawn.picture.width, int(y) + drawn.picture.height


def _background(rng, art, width, height, paper):
    how = rng.random()
    if how < 0.75:
        return Image.new('RGB', (width, height), paper)
    if how < 0.9:
        texture = Image.fromarray(np.asarray(art.backgrounds[rng.randrange(len(art.backgrounds))]))
        return texture.resize((width, height), Image.BILINEAR)
    ramp = Image.linear_gradient('L').resize((width, height))
    return Image.composite(Image.new('RGB', (width, height), paper),
                           Image.new('RGB', (width, height), mix(paper, rng.choice([(0, 0, 0), (90, 60, 200)]), 0.5)), ramp)


# Websites and apps.

def website(rng, art, width, height, with_boards=True):
    is_dark = rng.random() < 0.5
    paper = rng.choice([(22, 21, 18), (48, 46, 43), (32, 33, 36), (18, 18, 18), (38, 52, 70)] if is_dark else
                       [(255, 255, 255), (237, 235, 233), (245, 245, 245), (250, 244, 232), (222, 230, 238)])
    paint = (200, 200, 200) if is_dark else (50, 50, 50)
    picture = _background(rng, art, width, height, paper)
    draw = ImageDraw.Draw(picture)
    boards = []
    unit = max(width, height) / 100
    size = rng.uniform(1.1, 2.0) * unit * (1.5 if height > width else 1)
    panel = mix(paper, paint, 0.1)
    wants = with_boards
    if rng.random() < 0.6:
        bar = rng.uniform(3, 6) * unit
        draw.rectangle((0, 0, width, bar), fill=panel)
        write_lines(rng, art, picture, (unit, bar * 0.25, width * rng.uniform(0.3, 0.9), bar * 0.25 + size * 1.2), size, paint)
    if not wants:
        for _ in range(rng.randint(2, 7)):
            x, y = rng.uniform(0, 0.8) * width, rng.uniform(0.05, 0.85) * height
            area = (x, y, min(width, x + rng.uniform(0.15, 0.8) * width), min(height, y + rng.uniform(0.08, 0.6) * height))
            if rng.random() < 0.45:
                draw_distractor(rng, art, picture, area, paint, paper, boards)
            else:
                draw.rectangle(area, fill=panel if rng.random() < 0.5 else None)
                write_lines(rng, art, picture, (area[0] + size, area[1] + size, area[2] - size, area[3]), size, paint)
        return Scene(picture, boards, [])

    look = choose_look(rng, art, rng.random() < 0.05, paper)
    if rng.random() < 0.16:
        # Many small boards, as in a list of games.
        columns = rng.randint(2, 5) if width > height else rng.randint(1, 3)
        cell = width * rng.uniform(0.6, 1) / columns
        s = int(cell * rng.uniform(0.7, 0.92) / (8 + (1.3 if look.letters in ('outside', 'around') else 0) + 2 * look.frame))
        if s >= 9:
            left = rng.uniform(0, width - cell * columns)
            y = rng.uniform(0.05, 0.15) * height
            step = cell * rng.uniform(1, 1.25)
            while y + cell < height and len(boards) < 12:
                for column in range(columns):
                    if rng.random() < 0.93:
                        place = _paste_board(rng, art, picture, look, s, left + cell * column, y, boards)
                        if step - (place[3] - place[1]) > size:
                            write_lines(rng, art, picture, (place[0], place[3] + 1, place[2], place[3] + size * 1.4), size * 0.8, paint)
                y += step
            return Scene(picture, boards, [])

    share = rng.uniform(0.35, 1) if rng.random() < 0.8 else rng.uniform(0.18, 0.4)
    around = 8 + 2 * look.frame + (1.3 if look.letters in ('outside', 'around') else 0)
    s = max(8, int(min(width, height) * share / around))
    whole = s * around
    x = rng.uniform(0, max(0, width - whole)) if rng.random() < 0.8 else 0
    y = rng.uniform(0, max(0, height - whole))
    place = _paste_board(rng, art, picture, look, s, x, y, boards)
    left, top, right, bottom = place
    # What is beside the board: names, clocks, the evaluation, moves and buttons.
    if top > size * 2 and rng.random() < 0.7:
        write_lines(rng, art, picture, (left, top - size * 1.5, left + (right - left) * 0.5, top), size, paint)
        draw.rectangle((right - size * 5, top - size * 1.7, right, top - size * 0.2), fill=panel)
        draw.text((right - size * 4, top - size * 1.6), f'{rng.randint(0, 9)}:{rng.randint(10, 59)}', paint, art.font(art.fonts[0], size))
        if rng.random() < 0.3:
            draw_row(rng, art, picture, left + int((right - left) * 0.4), int(top - size * 1.6), int(size * 1.3), look)
    if height - bottom > size * 2 and rng.random() < 0.7:
        write_lines(rng, art, picture, (left, bottom + size * 0.3, left + (right - left) * 0.5, bottom + size * 1.6), size, paint)
        if height - bottom > size * 5:
            if rng.random() < 0.3:
                draw_row(rng, art, picture, left, int(bottom + size * 2), int(rng.uniform(0.5, 1) * s), look)
            else:
                write_lines(rng, art, picture, (left, bottom + size * 2, right, height), size, paint)
    if rng.random() < 0.35:
        thick = max(3, int(s * rng.uniform(0.15, 0.5)))
        part = top + (bottom - top) * rng.random()
        side = left - thick - rng.randint(0, 6) if rng.random() < 0.7 else right + rng.randint(0, 6)
        draw.rectangle((side, top, side + thick, part), fill=(64, 61, 57))
        draw.rectangle((side, part, side + thick, bottom), fill=(250, 250, 250))
    for area in ((right + size, top, width - size * 0.5, bottom), (size * 0.5, top, left - size * 2, bottom)):
        if area[2] - area[0] > size * 6 and rng.random() < 0.8:
            draw.rectangle(area, fill=panel)
            if rng.random() < 0.25:
                draw_distractor(rng, art, picture, area, paint, panel, boards)
            else:
                write_lines(rng, art, picture, (area[0] + size, area[1] + size, area[2] - size, area[3]), size, paint,
                            gap=rng.uniform(1.3, 2.2))
    if rng.random() < 0.2:
        _pointer(rng, draw, left, top, right, bottom, s)
    return Scene(picture, boards, [])


def draw_row(rng, art, picture, x, y, side, look):
    """Pieces in a row beside the board: captured ones, or those to put on it."""
    if look.printed or look.paint or side < 5:
        return
    for _ in range(rng.randint(2, 9)):
        kind = rng.randrange(12)
        sprite = art.sprite(look.pieces[kind], kind).resize((side, side), Image.BILINEAR)
        picture.paste(sprite, (x, y), sprite)
        x += round(side * rng.uniform(0.6, 1.1))


def _pointer(rng, draw, left, top, right, bottom, s):
    x, y = rng.uniform(left, right), rng.uniform(top, bottom)
    k = rng.uniform(12, 22) * max(0.6, s / 50)
    shape = [(0, 0), (0, 1), (0.24, 0.78), (0.4, 1.15), (0.55, 1.08), (0.4, 0.72), (0.7, 0.72)]
    draw.polygon([(x + a * k, y + b * k) for a, b in shape], fill=(255, 255, 255), outline=(0, 0, 0))


# Books.

def page(rng, art, width, height, with_boards=True, most=9):
    white = rng.random() < 0.45
    paper = (255, 255, 255) if white else tuple(rng.randint(*it) for it in ((225, 255), (215, 250), (185, 240)))
    grey = rng.choice([0, 0, rng.randint(10, 90)])
    ink = (grey, grey, grey) if rng.random() < 0.9 else (grey // 2, grey // 2, grey + 50)
    picture = Image.new('RGB', (width, height), paper)
    draw = ImageDraw.Draw(picture)
    edge_x, edge_y = width * rng.uniform(0.03, 0.13), height * rng.uniform(0.03, 0.1)
    columns = rng.choices([1, 2, 3], [5, 6, 1])[0]
    gutter = width * rng.uniform(0.02, 0.05)
    column_width = (width - 2 * edge_x - gutter * (columns - 1)) / columns
    size = max(6, height * rng.uniform(0.011, 0.019))
    path = rng.choice(art.fonts)
    font = art.font(path, size)
    boards = []
    look = choose_look(rng, art, rng.random() < 0.85, paper, ink)
    around = 8 + 2 * look.frame + 2 * look.frame_gap + (1.3 if look.letters in ('outside', 'around') else 0)
    exercises = with_boards and rng.random() < 0.35
    share = rng.uniform(0.55, 1) if columns > 1 else rng.uniform(0.3, 0.75)
    s = int(min(column_width * share, height * 0.45) / around)
    if s < 9:
        s = 9
    whole = s * around
    for column in range(columns):
        x, y = edge_x + column * (column_width + gutter), edge_y
        if rng.random() < 0.3:
            big = art.font(rng.choice(art.fonts), size * rng.uniform(1.3, 2.2))
            draw.text((x, y), words(rng, art, 3), ink, big)
            y += size * 3
        while y < height - edge_y - size * 2:
            room = height - edge_y - y
            if with_boards and len(boards) < most and room > whole + size * 2 and column_width >= whole and rng.random() < (0.97 if exercises else 0.45):
                left = x + (column_width - whole) / 2 if rng.random() < 0.8 else x
                place = _paste_board(rng, art, picture, look, s, left, y, boards)
                y = place[3] + size * rng.uniform(0.3, 1)
                if rng.random() < 0.6:
                    draw.text(((place[0] + place[2]) / 2, y), words(rng, art, rng.randint(1, 4)), ink, font, 'ma')
                    y += size * 1.5
                if not exercises and column_width - whole > size * 12 and rng.random() < 0.4:
                    write_lines(rng, art, picture, (place[2] + size, place[1], x + column_width, place[3]), size, ink, path)
                y += size
            elif not with_boards and rng.random() < 0.3:
                tall = min(room, height * rng.uniform(0.08, 0.35))
                draw_distractor(rng, art, picture, (x, y, x + column_width * rng.uniform(0.5, 1), y + tall), ink, paper, boards)
                y += tall + size
            else:
                tall = min(room, size * rng.uniform(4, 22))
                write_lines(rng, art, picture, (x, y, x + column_width, y + tall), size, ink, path)
                y += tall + size * 0.6
    if rng.random() < 0.15:
        # What is on the other side shines through.
        behind = picture.transpose(Image.FLIP_LEFT_RIGHT)
        shift = Image.new('RGB', picture.size, paper)
        shift.paste(behind, (rng.randint(-20, 20), rng.randint(-20, 20)))
        picture = Image.fromarray(np.minimum(np.asarray(picture), 255 - (255 - np.asarray(shift)) // rng.randint(5, 12)))
    return Scene(picture, boards, [])


def close(rng, art, printed, s):
    """One board that fills the picture, with a bit of what is around it."""
    look_paper = (255, 255, 255)
    if printed:
        if rng.random() < 0.5:
            look_paper = tuple(rng.randint(*it) for it in ((225, 255), (215, 250), (185, 240)))
        grey = rng.choice([0, 0, rng.randint(10, 90)])
        look = choose_look(rng, art, True, look_paper, (grey, grey, grey))
    else:
        look_paper = rng.choice([(22, 21, 18), (48, 46, 43), (255, 255, 255), (237, 235, 233), (90, 110, 90)])
        look = choose_look(rng, art, False, look_paper)
    boards = []
    drawn = draw_board(rng, art, look, s)
    spaces = [rng.choice([0, 0, rng.randint(1, 4), rng.randint(0, 2 * s)]) for _ in range(4)]
    width, height = drawn.picture.width + spaces[0] + spaces[2], drawn.picture.height + spaces[1] + spaces[3]
    picture = _background(rng, art, width, height, look_paper) if not printed else Image.new('RGB', (width, height), look_paper)
    draw = ImageDraw.Draw(picture)
    paint = (30, 30, 30) if sum(look_paper) > 380 else (210, 210, 210)
    size = max(7, s * rng.uniform(0.25, 0.5))
    if rng.random() < 0.6:
        write_lines(rng, art, picture, (0, rng.uniform(0, size), width, height), size, paint)
    x, y = spaces[:2]
    picture.paste(drawn.picture, (x, y))
    left, top, right, bottom = drawn.box
    corners = np.float64([(left, top), (right, top), (right, bottom), (left, bottom)]) + (x, y)
    boards.append(Board(corners, drawn.pieces, drawn.marked, drawn.bottom))
    if not printed and rng.random() < 0.15:
        _pointer(rng, draw, x, y, x + drawn.picture.width, y + drawn.picture.height, s)
    return Scene(picture, boards, [])


# What happens to a picture on its way.

def _solve(source, target):
    """The eight numbers that PIL needs to draw what is at [source] to [target]."""
    rows, values = [], []
    for (x, y), (u, v) in zip(target, source):
        rows += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        values += [u, v]
    return np.linalg.solve(np.float64(rows), np.float64(values))


def _map(numbers, points):
    a, b, c, d, e, f, g, h = numbers
    x, y = points[:, 0], points[:, 1]
    w = g * x + h * y + 1
    return np.stack([(a * x + b * y + c) / w, (d * x + e * y + f) / w], 1)


def turn(rng, art, scene, degrees):
    """Turns a page that was not straight in the scanner."""
    angle = math.radians(degrees)
    width, height = scene.picture.size
    c, s = math.cos(angle), math.sin(angle)
    new_width = round(abs(width * c) + abs(height * s))
    new_height = round(abs(width * s) + abs(height * c))

    def moved(points):
        p = points - (width / 2, height / 2)
        return np.stack([p[:, 0] * c - p[:, 1] * s + new_width / 2, p[:, 0] * s + p[:, 1] * c + new_height / 2], 1)

    edge = np.float64([(0, 0), (width, 0), (width, height), (0, height)])
    outside = rng.choice([(0, 0, 0), (255, 255, 255), (128, 128, 128), (60, 50, 45)])
    picture = scene.picture.transform((new_width, new_height), Image.PERSPECTIVE, _solve(edge, moved(edge)),
                                      Image.BICUBIC, fillcolor=outside)
    for board in scene.boards:
        board.corners = moved(board.corners)
    return Scene(picture, scene.boards, [])


def photograph(rng, art, scene, longest):
    """A photo of a page or a screen, from wherever somebody held the phone."""
    width, height = scene.picture.size
    scale = longest / max(width, height)
    out = (round(width * scale * rng.uniform(0.85, 1.1)), round(height * scale * rng.uniform(0.85, 1.1)))
    out = (min(out[0], longest), min(out[1], longest))
    strength = rng.choice([0.03, 0.08, 0.16])
    zoom = rng.uniform(0.8, 1.08)
    edge = np.float64([(0, 0), (width, 0), (width, height), (0, height)])
    target = (np.float64([(0, 0), (1, 0), (1, 1), (0, 1)]) - 0.5) * zoom + 0.5
    target += np.float64([[rng.uniform(-1, 1) for _ in range(2)] for _ in range(4)]) * strength
    angle = math.radians(rng.gauss(0, 4) if rng.random() < 0.8 else rng.uniform(-40, 40))
    c, s = math.cos(angle), math.sin(angle)
    target = (target - 0.5) * out
    target = np.stack([target[:, 0] * c - target[:, 1] * s, target[:, 0] * s + target[:, 1] * c], 1) + np.float64(out) / 2
    source = scene.picture
    # A picture that gets much smaller would flicker.
    factor = max(1, int(max(width / out[0], height / out[1]) / zoom + 0.3))
    if factor > 1:
        source = source.reduce(factor)
        edge = edge / factor
    table = Image.fromarray(np.asarray(art.backgrounds[rng.randrange(len(art.backgrounds))])).resize(out, Image.BILINEAR)
    back, forth = _solve(edge, target), _solve(target, edge)
    bend = rng.uniform(-0.03, 0.03) * out[1] if rng.random() < 0.3 else 0
    if abs(bend) > 1:
        # The page is not flat: its lines are a bit curved.
        phase = rng.uniform(0, math.pi)
        cells = 16
        mesh = []

        def lift(x):
            return bend * math.sin(phase + math.pi * x / out[0])

        # Small cells, because within each of them PIL knows nothing of the distance.
        for i in range(cells):
            x1, x2 = round(out[0] * i / cells), round(out[0] * (i + 1) / cells)
            for j in range(cells):
                y1, y2 = round(out[1] * j / cells), round(out[1] * (j + 1) / cells)
                quad = _map(back, np.float64([(x1, y1 - lift(x1)), (x1, y2 - lift(x1)), (x2, y2 - lift(x2)), (x2, y1 - lift(x2))]))
                mesh.append(((x1, y1, x2, y2), tuple(quad.ravel())))
        layer = source.transform(out, Image.MESH, mesh, Image.BILINEAR)
        mask = Image.new('L', source.size, 255).transform(out, Image.MESH, mesh, Image.BILINEAR)
    else:
        layer = source.transform(out, Image.PERSPECTIVE, back, Image.BILINEAR)
        mask = Image.new('L', source.size, 255).transform(out, Image.PERSPECTIVE, back, Image.BILINEAR)
    table.paste(layer, (0, 0), mask)
    for board in scene.boards:
        corners = _map(forth, board.corners / factor)
        if abs(bend) > 1:
            corners[:, 1] += bend * np.sin(phase + np.pi * corners[:, 0] / out[0])
        board.corners = corners
    return Scene(_light(rng, table), scene.boards, [])


def _light(rng, picture):
    """Uneven light, shadows, reflections, and the pattern that one gets from photographing a screen."""
    width, height = picture.size
    small = (max(2, width // 4), max(2, height // 4))
    light = 1 - grey_noise(rng, *small, 2) * rng.uniform(0, 0.45)
    y, x = np.mgrid[0:small[1], 0:small[0]].astype(np.float32)
    if rng.random() < 0.3:
        # The shadow of a hand or a phone.
        angle = rng.uniform(0, 2 * math.pi)
        away = x * math.cos(angle) + y * math.sin(angle)
        away -= rng.uniform(away.min(), away.max())
        light *= 1 - np.clip(away / rng.uniform(1, 30), 0, 1) * rng.uniform(0.15, 0.5)
    pixels = np.asarray(picture, np.float32) * np.asarray(Image.fromarray(light).resize((width, height), Image.BILINEAR))[..., None]
    if rng.random() < 0.2:
        cx, cy, r = rng.uniform(0, small[0]), rng.uniform(0, small[1]), rng.uniform(0.05, 0.3) * small[0]
        glare = np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / (2 * r * r)) * rng.uniform(40, 170)
        pixels += np.asarray(Image.fromarray(glare).resize((width, height), Image.BILINEAR))[..., None]
    if rng.random() < 0.3:
        y, x = np.mgrid[0:height, 0:width].astype(np.float32)
        angle, length = rng.uniform(0, math.pi), rng.uniform(2.1, 14)
        wave = np.sin((x * math.cos(angle) + y * math.sin(angle)) * 2 * math.pi / length)
        pixels *= 1 + wave[..., None] * np.float32([rng.uniform(0, 0.1) for _ in range(3)])
    return Image.fromarray(np.uint8(np.clip(pixels, 0, 255)))


_noise = None


def spoil(rng, scene, amount=1.0):
    """Blur, noise, other colours, and what saving as JPEG does. An amount of 0 leaves it as it is."""
    global _noise
    if _noise is None:
        _noise = np.random.default_rng(3).normal(0, 1, (1200, 1200, 3)).astype(np.float32)
    picture = scene.picture
    width, height = picture.size
    if rng.random() < 0.35 * amount:
        smaller = rng.uniform(0.45, 0.95)
        picture = picture.resize((max(8, int(width * smaller)), max(8, int(height * smaller))), rng.choice([Image.BILINEAR, Image.BICUBIC, Image.BOX]))
        if rng.random() < 0.6:
            picture = picture.resize((width, height), rng.choice([Image.BILINEAR, Image.BICUBIC]))
        else:
            for board in scene.boards:
                board.corners = board.corners * (picture.width / width, picture.height / height)
    if rng.random() < 0.25 * amount:
        picture = picture.filter(ImageFilter.GaussianBlur(rng.uniform(0.3, 1.3)))
    if rng.random() < 0.06 * amount:
        cells = [0.0] * 25
        for i in range(5):
            cells[rng.choice([i * 5 + 2, 10 + i]) if rng.random() < 0.5 else 10 + i] = 1
        picture = picture.filter(ImageFilter.Kernel((5, 5), cells, sum(cells)))
    if rng.random() < 0.5 * amount:
        bright, contrast, gamma = rng.uniform(-35, 35), rng.uniform(0.55, 1.25), math.exp(rng.gauss(0, 0.25))
        steps = (np.arange(256) / 255) ** gamma * 255
        table = []
        for _ in range(3):
            table += np.clip((steps - 128) * contrast * rng.uniform(0.93, 1.07) + 128 + bright, 0, 255).astype(int).tolist()
        picture = picture.point(table)
    if rng.random() < 0.06 * amount:
        picture = picture.convert('L').convert('RGB')
    if rng.random() < 0.35 * amount:
        pixels = np.asarray(picture, np.float32)
        h, w = pixels.shape[:2]
        if h <= 1200 and w <= 1200:
            y, x = rng.randint(0, 1200 - h), rng.randint(0, 1200 - w)
            noise = _noise[y:y + h, x:x + w]
            if rng.random() < 0.3:
                pixels = np.where(noise[..., :1] > rng.uniform(2.3, 3.3), rng.choice([0, 255]), pixels)
            else:
                pixels = pixels + (noise if rng.random() < 0.5 else noise[..., :1]) * rng.uniform(2, 16)
            picture = Image.fromarray(np.uint8(np.clip(pixels, 0, 255)))
    if rng.random() < 0.5 * amount:
        file = io.BytesIO()
        picture.save(file, 'JPEG', quality=rng.randint(22, 95), subsampling=rng.choice([0, 2]))
        picture = Image.open(io.BytesIO(file.getvalue())).convert('RGB')
    return Scene(picture, scene.boards, scene.unclear)


def quarter_turns(scene, count):
    """Turns the picture by [count] times 90 degrees to the left."""
    for _ in range(count % 4):
        width = scene.picture.width
        scene.picture = scene.picture.transpose(Image.ROTATE_90)
        for board in scene.boards:
            board.corners = np.stack([board.corners[:, 1], width - board.corners[:, 0]], 1)
    return scene


def _visible(scene):
    """Takes out the boards that are partly outside the picture, and says where they are."""
    width, height = scene.picture.size
    scene.others = [it for it in scene.boards if it.pieces is None]
    boards = []
    for board in scene.boards:
        if board.pieces is None:
            continue
        side = np.linalg.norm(board.corners[1] - board.corners[0]) / 8
        low, high = board.corners.min(0), board.corners.max(0)
        if low[0] < -side * 0.25 or low[1] < -side * 0.25 or high[0] > width + side * 0.25 or high[1] > height + side * 0.25:
            if high[0] > 0 and high[1] > 0 and low[0] < width and low[1] < height:
                scene.unclear.append((*low, *high))
        else:
            boards.append(board)
    scene.boards = boards
    return scene


SHAPES = [(16, 9), (16, 10), (4, 3), (3, 4), (9, 19.5), (9, 16), (10, 14), (1, 1), (21, 9), (5, 7)]


def choose_scene(rng, art, longest=None, kind=None, clean=False):
    """A picture of any kind, as it would reach the app."""
    longest = longest or round(rng.uniform(380, 1000))
    kind = kind or rng.choices(['website', 'page', 'close', 'nothing'], [42, 36, 10, 12])[0]
    a, b = rng.choice(SHAPES if kind != 'page' else [(5, 7), (3, 4), (2, 3), (10, 14), (4, 3)])
    width, height = (longest, round(longest * b / a)) if a > b else (round(longest * a / b), longest)
    if kind == 'website':
        scene = website(rng, art, width, height)
    elif kind == 'page':
        scene = page(rng, art, width, height)
    elif kind == 'close':
        scene = close(rng, art, rng.random() < 0.4, max(9, int(longest / rng.uniform(8.3, 12))))
    else:
        scene = (page if rng.random() < 0.5 else website)(rng, art, width, height, with_boards=False)
    if clean:
        return _visible(scene)
    how = rng.random()
    if how < 0.25:
        scene = photograph(rng, art, scene, longest)
    elif how < 0.4:
        scene = turn(rng, art, scene, rng.gauss(0, 2.5) if rng.random() < 0.5 else rng.uniform(-45, 45))
    scene = spoil(rng, scene)
    if rng.random() < 0.05:
        scene = quarter_turns(scene, rng.randint(1, 3))
    return _visible(scene)


if __name__ == '__main__':
    import random
    import sys
    import time
    from artwork import Artwork
    art = Artwork(sys.argv[1])
    rng = random.Random(int(sys.argv[3]) if len(sys.argv) > 3 else 5)
    sheet = Image.new('RGB', (6 * 330, 5 * 330), (90, 0, 90))
    spent = 0
    for i in range(30):
        began = time.time()
        scene = choose_scene(rng, art)
        spent += time.time() - began
        picture = scene.picture.copy()
        draw = ImageDraw.Draw(picture)
        for board in scene.boards + scene.others:
            points = [tuple(it) for it in board.corners]
            draw.line(points + points[:1], (255, 0, 0), 3)
            draw.ellipse((points[0][0] - 6, points[0][1] - 6, points[0][0] + 6, points[0][1] + 6), fill=(0, 0, 255))
        picture.thumbnail((326, 326))
        sheet.paste(picture, (i % 6 * 330, i // 6 * 330))
    print(spent / 30)
    sheet.save(sys.argv[2])
