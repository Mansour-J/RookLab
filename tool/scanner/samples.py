"""Makes what the networks learn from out of whole pictures, in several processes at the same time."""

import math
import multiprocessing
import queue
import random
import traceback
from multiprocessing import shared_memory

import numpy as np
from PIL import Image

from artwork import Artwork
from scenes import _solve, _visible, choose_scene, close, photograph, quarter_turns, spoil, turn

# How large the pictures are that the three networks look at. Around a board they see one square more on each side.
FIND = 384
STRAIGHTEN_SQUARE, READ_SQUARE = 16, 32
STRAIGHTEN, READ = 10 * STRAIGHTEN_SQUARE, 10 * READ_SQUARE
MOST_BOARDS, MOST_UNCLEAR = 16, 4
OUTSIDE = (128, 128, 128)


def shrink(picture, longest=FIND):
    """Makes a picture smaller, if it is larger than the network that finds boards wants it."""
    scale = min(1, longest / max(picture.size))
    size = (max(1, round(picture.width * scale)), max(1, round(picture.height * scale)))
    return (picture.resize(size, Image.BOX) if scale < 1 else picture), size[0] / picture.width, size[1] / picture.height


def straighten(picture, corners, square, smaller=None):
    """Draws the board with these corners as if it was seen from straight above, with one more square on each side."""
    corners = np.float64(corners)
    sides = np.linalg.norm(corners - np.roll(corners, 1, 0), axis=1).mean() / (8 * square)
    halvings = max(0, round(math.log2(max(sides, 1e-3))))
    smaller = {} if smaller is None else smaller
    if halvings not in smaller:
        smaller[halvings] = picture.reduce(2 ** halvings) if halvings else picture
    edge = np.float64([(1, 1), (9, 1), (9, 9), (1, 9)]) * square
    numbers = _solve(corners / 2 ** halvings, edge)
    return smaller[halvings].transform((10 * square, 10 * square), Image.PERSPECTIVE, numbers, Image.BILINEAR, fillcolor=OUTSIDE)


def _to_picture(corners, points):
    """Where [points], counted in squares from the top left corner of the board, are in the picture."""
    from scenes import _map
    return _map(_solve(corners, np.float64([(0, 0), (8, 0), (8, 8), (0, 8)])), np.float64(points))


def _upright(corners):
    """The same corners, beginning with the one that is at the top left of the picture."""
    across = corners[1] - corners[0] + corners[2] - corners[3]
    turns = round(math.atan2(across[1], across[0]) / (math.pi / 2)) % 4
    return np.roll(corners, turns, 0)


NOMINAL = np.float64([(0, 0), (8, 0), (8, 8), (0, 8)])


def _wrong(chance, size):
    """Corners that are off by [size] squares."""
    shift, zoom = chance.normal(0, size * 0.7, 2), 1 + chance.normal(0, size * 0.12)
    return (NOMINAL - 4) * zoom + 4 + shift + chance.normal(0, size * 0.5, (4, 2))


def close_scene(rng, art):
    """A picture of little more than one board, which is quick to draw."""
    printed = rng.random() < 0.45
    s = int(math.exp(rng.uniform(math.log(12), math.log(64))))
    scene = close(rng, art, printed, s)
    how = rng.random()
    if how < 0.25:
        scene = photograph(rng, art, scene, max(scene.picture.size))
    elif how < 0.35:
        scene = turn(rng, art, scene, rng.gauss(0, 3))
    scene = spoil(rng, scene)
    return _visible(scene)


class Pack:
    """The samples of one step for all three networks, as plain arrays in one piece of memory."""

    def __init__(self, counts, buffer=None):
        finds, straightens, reads = counts
        self.shapes = {
            'find': ((finds, FIND, FIND, 3), np.uint8),
            'boards': ((finds, MOST_BOARDS, 4, 2), np.float32),
            'unclear': ((finds, MOST_UNCLEAR, 4), np.float32),
            'straighten': ((straightens, STRAIGHTEN, STRAIGHTEN, 3), np.uint8),
            'corners': ((straightens, 4, 2), np.float32),
            'read': ((reads, READ, READ, 3), np.uint8),
            'pieces': ((reads, 64), np.int8),  # -1: not to be learnt from
            'marked': ((reads, 64), np.int8),
            'bottom': ((reads,), np.int8),
            'turns': ((reads,), np.int8),
            'is_board': ((reads,), np.int8),
        }
        self.size = sum(int(np.prod(shape)) * np.dtype(kind).itemsize for shape, kind in self.shapes.values())
        buffer = buffer if buffer is not None else bytearray(self.size)
        at = 0
        for name, (shape, kind) in self.shapes.items():
            array = np.ndarray(shape, kind, buffer, at)
            setattr(self, name, array)
            at += array.nbytes

    def copy(self):
        return {name: getattr(self, name).copy() for name in self.shapes}


def _add_read(rng, chance, pack, at, scene, smaller):
    board = rng.choice(scene.boards)
    size = rng.choice([0.02, 0.05, 0.05, 0.1, 0.16])
    points, turns, is_board = _wrong(chance, size), 0, 1
    how = rng.random()
    if how < 0.06:
        # It is not where somebody thought.
        points = _wrong(chance, rng.uniform(0.8, 2.5))
        points += np.float64([rng.choice([-1, 1]) * rng.uniform(0.7, 9), rng.choice([-1, 0, 0, 1]) * rng.uniform(0.7, 9)])
        is_board = 0
    elif how < 0.14:
        turns = rng.randint(1, 3)
        points = np.roll(points, turns, 0)
    pack.read[at] = np.asarray(straighten(scene.picture, _to_picture(board.corners, points), READ_SQUARE, smaller))
    learns = is_board and not turns
    pack.pieces[at] = board.pieces if learns else -1
    pack.marked[at] = board.marked if learns else -1
    pack.bottom[at] = board.bottom if learns else -1
    pack.turns[at] = turns if is_board else -1
    pack.is_board[at] = is_board


def _add_nothing(rng, chance, pack, at, scene):
    """Something in a picture that is not a board."""
    if scene.others and rng.random() < 0.9:
        corners = _to_picture(rng.choice(scene.others).corners, _wrong(chance, 0.05))
    else:
        width, height = scene.picture.size
        side = rng.uniform(0.1, 0.9) * min(width, height)
        x, y = rng.uniform(0, width - side), rng.uniform(0, height - side)
        corners = np.float64([(x, y), (x + side, y), (x + side, y + side), (x, y + side)])
    pack.read[at] = np.asarray(straighten(scene.picture, corners, READ_SQUARE))
    pack.pieces[at], pack.marked[at], pack.bottom[at], pack.turns[at], pack.is_board[at] = -1, -1, -1, -1, 0


def _add_straighten(rng, chance, pack, at, scene, smaller):
    board = rng.choice(scene.boards)
    points = _wrong(chance, rng.choice([0.05, 0.15, 0.3, 0.5]))
    if rng.random() < 0.1:
        points += np.float64([rng.choice([-1, 0, 1]), rng.choice([-1, 0, 1])]) * rng.uniform(0.5, 1.1)
    from scenes import _map
    guess = _to_picture(board.corners, points)
    picture = straighten(scene.picture, guess, STRAIGHTEN_SQUARE, smaller)
    # Where the real corners are in what the network sees.
    pack.corners[at] = _map(_solve(NOMINAL, guess), board.corners) - NOMINAL
    pack.straighten[at] = np.asarray(picture)


def fill(pack, rng, art):
    chance = np.random.default_rng(rng.getrandbits(32))
    finds, straightens, reads = len(pack.find), len(pack.straighten), len(pack.read)
    a = b = 0
    for at in range(finds):
        scene = choose_scene(rng, art, round(rng.uniform(300, 900)))
        small, across, down = shrink(scene.picture)
        pack.find[at] = 0
        pack.find[at, :small.height, :small.width] = np.asarray(small)
        pack.boards[at] = np.nan
        for i, board in enumerate(scene.boards[:MOST_BOARDS]):
            pack.boards[at, i] = _upright(board.corners * (across, down))
        pack.unclear[at] = np.nan
        for i, area in enumerate(scene.unclear[:MOST_UNCLEAR]):
            pack.unclear[at, i] = np.float32(area) * (across, down, across, down)
        smaller = {}
        if scene.boards:
            for _ in range(min(2, len(scene.boards))):
                if b < reads:
                    _add_read(rng, chance, pack, b, scene, smaller)
                    b += 1
            for _ in range(2):
                if a < straightens:
                    _add_straighten(rng, chance, pack, a, scene, smaller)
                    a += 1
        if b < reads and (scene.others or not scene.boards):
            _add_nothing(rng, chance, pack, b, scene)
            b += 1
    while a < straightens or b < reads:
        scene = close_scene(rng, art)
        if not scene.boards:
            continue
        smaller = {}
        # Drawing takes longest, so each picture is used twice, from a slightly different place.
        for _ in range(2):
            if b < reads:
                _add_read(rng, chance, pack, b, scene, smaller)
                b += 1
        if a < straightens:
            _add_straighten(rng, chance, pack, a, scene, smaller)
            a += 1


def _work(work, split, counts, name, seed, free, full):
    memory = shared_memory.SharedMemory(name)
    size = Pack(counts).size
    art = Artwork(work, split)
    rng = random.Random(seed)
    while True:
        try:
            slot = free.get(timeout=5)
        except queue.Empty:
            # Whoever wanted the pictures may have been stopped.
            if not multiprocessing.parent_process().is_alive():
                break
            continue
        pack = Pack(counts, memory.buf[slot * size:(slot + 1) * size])
        while True:
            try:
                fill(pack, rng, art)
                break
            except (ValueError, np.linalg.LinAlgError):
                # Now and then something has no size at all. Another picture is as good.
                traceback.print_exc()
        full.put(slot)


class Packs:
    """An endless stream of packs from several processes."""

    def __init__(self, work, split, counts, workers, seed):
        self.counts, slots = counts, workers * 2 + 2
        self.size = Pack(counts).size
        self.memory = shared_memory.SharedMemory(create=True, size=self.size * slots)
        context = multiprocessing.get_context('spawn')
        self.free, self.full = context.Queue(), context.Queue()
        for slot in range(slots):
            self.free.put(slot)
        self.workers = [context.Process(target=_work, daemon=True, args=(
            work, split, counts, self.memory.name, seed * 1000 + i, self.free, self.full)) for i in range(workers)]
        for worker in self.workers:
            worker.start()

    def next(self):
        while True:
            try:
                slot = self.full.get(timeout=60)
                break
            except queue.Empty:
                if not any(worker.is_alive() for worker in self.workers):
                    raise RuntimeError('The processes that draw have stopped')
        pack = Pack(self.counts, self.memory.buf[slot * self.size:(slot + 1) * self.size]).copy()
        self.free.put(slot)
        return pack

    def close(self):
        for worker in self.workers:
            worker.terminate()
        self.memory.close()


if __name__ == '__main__':
    import sys
    import time
    art = Artwork(sys.argv[1])
    rng = random.Random(7)
    pack = Pack((8, 24, 32))
    began = time.time()
    fill(pack, rng, art)
    print(f'{time.time() - began:.2f} s, {pack.size / 1e6:.1f} MB')
    sheet = Image.new('RGB', (8 * 322, 4 * 322 + 3 * 162))
    for i in range(32):
        sheet.paste(Image.fromarray(pack.read[i]), (i % 8 * 322, i // 8 * 322))
    for i in range(24):
        sheet.paste(Image.fromarray(pack.straighten[i]), (i % 8 * 162, 4 * 322 + i // 8 * 162))
    sheet.save(sys.argv[2])
    print(pack.is_board, pack.turns, pack.bottom)
