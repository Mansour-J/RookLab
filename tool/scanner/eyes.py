"""Does with a picture what lib/scanner/eyes.dart does, so that it can be measured quickly."""

import math

import numpy as np
import torch
from PIL import Image

from export import load
from samples import FIND, NOMINAL, READ_SQUARE, STRAIGHTEN_SQUARE, shrink, straighten
from scenes import _map, _solve

PLACE = 8
LEAST_FOUND = -1.5
MOST_BOARDS = 40


def side_of(corners):
    return np.linalg.norm(corners - np.roll(corners, -1, 0), axis=1).mean()


def is_same(a, b):
    return np.linalg.norm(a.mean(0) - b.mean(0)) < 0.5 * max(side_of(a), side_of(b))


def is_shape(corners):
    side = side_of(corners)
    if not math.isfinite(side) or side < 16:
        return False
    a = np.roll(corners, -1, 0) - corners
    b = np.roll(a, -1, 0)
    return bool((a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0] >= 0.15 * side * side).all())


def chances(scores, doubt=1.0, sense=True):
    """How likely each of the thirteen things is on each square. With some sense for chess: a side has one king, and
    pawns are never on the first and the last rank. So a second king is rather the next best thing."""
    chance = np.exp(scores[:, :13] / doubt - (scores[:, :13] / doubt).max(1, keepdims=True))
    chance /= chance.sum(1, keepdims=True)
    if not sense:
        return chance
    chance[:8, [1, 7]] *= 0.01
    chance[56:, [1, 7]] *= 0.01
    chance /= chance.sum(1, keepdims=True)
    for king in (6, 12):
        places = np.flatnonzero(chance.argmax(1) == king)
        if len(places):
            others = np.arange(64) != places[chance[places, king].argmax()]
            chance[others, king] *= 0.02
        else:
            part = chance[:, king] / chance.max(1)
            if part.max() > 0.02:
                chance[part.argmax(), king] *= 50
        chance /= chance.sum(1, keepdims=True)
    return chance


class Eyes:
    def __init__(self, work, name, whole=True, device=None):
        self.device = device = device or ('cuda' if torch.cuda.is_available() else 'cpu')
        nets = load(work, name, whole)
        self.find, self.straighten, self.read = (nets[it].to(device) for it in ('find', 'straighten', 'read'))

    def _see(self, net, pictures):
        x = torch.from_numpy(np.stack(pictures)).to(self.device).permute(0, 3, 1, 2).float()
        with torch.no_grad():
            return net(x)

    def find_boards(self, picture, scores=False):
        small, _, _ = shrink(picture)
        width, height = (math.ceil(it / 32) * 32 for it in small.size)
        pixels = np.zeros((height, width, 3), np.uint8)
        pixels[:small.height, :small.width] = np.asarray(small)
        out = self._see(self.find, [pixels])[0]
        heat = out[0]
        around = torch.nn.functional.max_pool2d(heat[None, None], 3, 1, 1)[0, 0]
        rows, columns = ((heat >= LEAST_FOUND) & (heat >= around)).nonzero(as_tuple=True)
        order = heat[rows, columns].argsort(descending=True)
        scale = max(1, max(picture.size) / FIND)
        result, heats = [], []
        for row, column in zip(rows[order].tolist(), columns[order].tolist()):
            middle = np.float64([(column + 0.5) * PLACE, (row + 0.5) * PLACE])
            corners = (middle + out[1:, row, column].cpu().numpy().reshape(4, 2).astype(np.float64) * 64) * scale
            if is_shape(corners) and not any(is_same(it, corners) for it in result):
                result.append(corners)
                heats.append(float(heat[row, column]))
            if len(result) == MOST_BOARDS:
                break
        return list(zip(result, heats)) if scores else result

    def correct(self, picture, corners, smaller, times=2):
        for _ in range(times):
            off = self._see(self.straighten, [np.asarray(straighten(picture, corners, STRAIGHTEN_SQUARE, smaller))])[0]
            corners = _map(_solve(corners, NOMINAL), NOMINAL + off.cpu().numpy())
            if not is_shape(corners):
                return None
        return corners

    def read_board(self, picture, corners, smaller):
        squares, board = self._see(self.read, [np.asarray(straighten(picture, corners, READ_SQUARE, smaller))])
        return squares[0].cpu().numpy(), board[0].cpu().numpy()

    def look(self, picture, again=False):
        """Each board as its corners, the scores for its squares, and those for the whole."""
        smaller, found = {}, []
        for about in self.find_boards(picture):
            corners = self.correct(picture, about, smaller)
            if corners is None:
                continue
            squares, board = self.read_board(picture, corners, smaller)
            if board[5] < 0:
                continue
            turns = int(board[1:5].argmax())
            if turns:
                corners = np.roll(corners, -turns, 0)
                squares, board = self.read_board(picture, corners, smaller)
            if again and chances(squares).max(1).min() < 0.95:
                other = _map(_solve(corners, NOMINAL), (NOMINAL - 4) * 1.02 + 4 + (0.06, -0.05))
                squares2, board2 = self.read_board(picture, other, smaller)
                squares, board = (squares + squares2) / 2, (board + board2) / 2
            if not any(is_same(it[0], corners) for it in found):
                found.append((corners, squares, board))
        return found


if __name__ == '__main__':
    import sys
    from artwork import KINDS
    eyes = Eyes(sys.argv[1], sys.argv[2])
    for path in sys.argv[3:]:
        print(path)
        picture = Image.open(path)
        flat = Image.new('RGBA', picture.size, 'white')
        picture = Image.alpha_composite(flat, picture.convert('RGBA')).convert('RGB')
        for corners, squares, board in eyes.look(picture):
            chance = chances(squares)
            best = chance.argmax(1)
            rows = [''.join('.' if it == 0 else KINDS[it - 1][1] if it < 7 else KINDS[it - 1][1].lower()
                            for it in best[row * 8:row * 8 + 8]) for row in range(8)]
            print('  ', '/'.join(rows), 'black below' if board[0] > 0 else 'white below', f'{chance.max(1).min():.3f}',
                  'marked', np.flatnonzero(squares[:, 13] > 0).tolist(), corners.round().astype(int).tolist())
