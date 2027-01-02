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


class Eyes:
    def __init__(self, work, name, whole=True, device='cuda'):
        self.device = device
        nets = load(work, name, whole)
        self.find, self.straighten, self.read = (nets[it].to(device) for it in ('find', 'straighten', 'read'))

    def _see(self, net, pictures):
        x = torch.from_numpy(np.stack(pictures)).to(self.device).permute(0, 3, 1, 2).float()
        with torch.no_grad():
            return net(x)

    def find_boards(self, picture):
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
        result = []
        for row, column in zip(rows[order].tolist(), columns[order].tolist()):
            middle = np.float64([(column + 0.5) * PLACE, (row + 0.5) * PLACE])
            corners = (middle + out[1:, row, column].cpu().numpy().reshape(4, 2).astype(np.float64) * 64) * scale
            if is_shape(corners) and not any(is_same(it, corners) for it in result):
                result.append(corners)
            if len(result) == MOST_BOARDS:
                break
        return result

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

    def look(self, picture):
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
            chance = torch.softmax(torch.from_numpy(squares[:, :13]), 1).numpy()
            best = squares[:, :13].argmax(1)
            rows = [''.join('.' if it == 0 else KINDS[it - 1][1] if it < 7 else KINDS[it - 1][1].lower()
                            for it in best[row * 8:row * 8 + 8]) for row in range(8)]
            print('  ', '/'.join(rows), 'black below' if board[0] > 0 else 'white below', f'{chance.max(1).min():.3f}',
                  'marked', np.flatnonzero(squares[:, 13] > 0).tolist(), corners.round().astype(int).tolist())
