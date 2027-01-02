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
# What is no board gets less than this from the last network. Boards get more than 7.
LEAST_BOARD = 5.0
MOST_BOARDS = 40
# How often the corners are corrected at most, and with which change, in squares, that is good enough.
MOST_CORRECTIONS, CLOSE_ENOUGH = 4, 0.1
# A board on which every square is as sure as this is looked at only once. Others are looked at from these places, too:
# how much larger the board is there, and how far it moves, in squares.
SURE_ENOUGH = 0.8
OTHER_PLACES = [(1.02, 0.06, -0.05), (0.98, -0.06, 0.05)]
# Scores are divided by this, because the networks are a bit too sure of what they say.
DOUBT = 1.25


def side_of(corners):
    return np.linalg.norm(corners - np.roll(corners, -1, 0), axis=1).mean()


def is_same(a, b):
    return np.linalg.norm(a.mean(0) - b.mean(0)) < 0.5 * max(side_of(a), side_of(b))


def on_its_corner(corners):
    """The same place, turned by an eighth. A board that stands on its corner looks to the first network like a smaller
    one that does not."""
    middle = corners.mean(0)
    x, y = ((corners - middle) * 1.2 * math.sqrt(0.5)).T
    return np.stack([x - y, x + y], 1) + middle


def is_shape(corners):
    side = side_of(corners)
    if not math.isfinite(side) or side < 16:
        return False
    a = np.roll(corners, -1, 0) - corners
    b = np.roll(a, -1, 0)
    return bool((a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0] >= 0.15 * side * side).all())


# How many of each of the six kinds a side usually has at most, and how much less likely each one more is. People do get a
# second queen or a third knight, so for these it is less than the 5.7 between what the network is sure of and the rest.
USUAL = np.array([8, 2, 2, 2, 1, 1])
ONE_MORE = np.array([12.0, 4, 4, 4, 4, 7])
NO_KING, SAME_COLOUR, PAWN_AT_EDGE = 5.0, 3.0, 4.6
AT_EDGE = np.arange(64) // 8 % 7 == 0
COLOUR = (np.arange(64) // 8 + np.arange(64) % 8) % 2


def _after_all(scores, pieces):
    """The scores of each square, when the others have these pieces."""
    result = scores.copy()
    for kind in range(1, 13):
        own = pieces == kind
        # How many the other squares have.
        others = own.sum() - own
        role = (kind - 1) % 6
        result[:, kind] -= np.where(others >= USUAL[role], ONE_MORE[role], 0)
        if role == 5:
            result[:, kind] += np.where(others == 0, NO_KING, 0)
        if role == 2:
            same = np.array([own[COLOUR == it].sum() for it in (0, 1)])[COLOUR] - own
            result[:, kind] -= np.where((others == 1) & (same == 1), SAME_COLOUR, 0)
    return result


def chances(scores, doubt=DOUBT, sense=True):
    """How likely each of the thirteen things is on each square. With some sense for chess: pawns are never on the first
    and the last rank, and a side has one king and no more than eight pawns, two rooks and so on. Begins with what the
    network says, and then changes what is most unlikely until all of it fits."""
    scores = scores[:, :13].astype(np.float64) / doubt
    if sense:
        scores[np.ix_(AT_EDGE, [1, 7])] -= PAWN_AT_EDGE
        pieces = scores.argmax(1)
        for _ in range(64):
            fits = _after_all(scores, pieces)
            gain = fits.max(1) - fits[np.arange(64), pieces]
            square = gain.argmax()
            if gain[square] <= 0:
                break
            pieces[square] = fits[square].argmax()
        scores = fits
    chance = np.exp(scores - scores.max(1, keepdims=True))
    return chance / chance.sum(1, keepdims=True)


def understand(looks, doubt=None, sense=True):
    """What is on each square, and how sure that is, after one or more looks at the same board. What looks different from
    a slightly different place is not sure, and neither is what only the rules of chess say."""
    doubt = doubt or DOUBT
    pieces = chances(np.mean([squares for squares, _ in looks], 0), doubt, sense).argmax(1)
    each = [chances(squares, doubt, by)[np.arange(64), pieces] for squares, _ in looks for by in (sense, False)]
    return pieces, np.mean(each, 0)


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

    def correct(self, picture, corners, smaller):
        """Moves the corners to where they really are. Twice is nearly always enough, but not for a board that stands on
        its corner."""
        for times in range(MOST_CORRECTIONS):
            off = self._see(self.straighten, [np.asarray(straighten(picture, corners, STRAIGHTEN_SQUARE, smaller))])[0].cpu().numpy()
            corners = _map(_solve(corners, NOMINAL), NOMINAL + off)
            if not is_shape(corners):
                return None
            if times > 0 and np.linalg.norm(off, axis=1).max() < CLOSE_ENOUGH:
                break
        return corners

    def read_board(self, picture, corners, smaller):
        squares, board = self._see(self.read, [np.asarray(straighten(picture, corners, READ_SQUARE, smaller))])
        return squares[0].cpu().numpy(), board[0].cpu().numpy()

    def read_from(self, picture, about, smaller):
        """The corners of the board that is about there, and what the network says. None if there is none."""
        corners = self.correct(picture, about, smaller)
        if corners is None:
            return None
        squares, board = self.read_board(picture, corners, smaller)
        return (corners, squares, board) if board[5] > LEAST_BOARD else None

    def look(self, picture):
        """Each board as its corners, and the scores for its squares and for the whole from one or more looks."""
        smaller, found = {}, []
        for about in self.find_boards(picture):
            seen = self.read_from(picture, about, smaller) or self.read_from(picture, on_its_corner(about), smaller)
            if seen is None:
                continue
            corners, squares, board = seen
            turns = int(board[1:5].argmax())
            if turns:
                corners = np.roll(corners, -turns, 0)
                squares, board = self.read_board(picture, corners, smaller)
            if any(is_same(it[0], corners) for it in found):
                continue
            looks = [(squares, board)]
            if understand(looks)[1].min() < SURE_ENOUGH:
                for size, *shift in OTHER_PLACES:
                    other = _map(_solve(corners, NOMINAL), (NOMINAL - 4) * size + 4 + shift)
                    looks.append(self.read_board(picture, other, smaller))
            found.append((corners, looks))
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
        for corners, looks in eyes.look(picture):
            best, sure = understand(looks)
            squares, board = (np.mean(it, 0) for it in zip(*looks))
            rows = [''.join('.' if it == 0 else KINDS[it - 1][1] if it < 7 else KINDS[it - 1][1].lower()
                            for it in best[row * 8:row * 8 + 8]) for row in range(8)]
            print('  ', '/'.join(rows), 'black below' if board[0] > 0 else 'white below', f'{sure.min():.3f}',
                  'marked', np.flatnonzero(squares[:, 13] > 0).tolist(), corners.round().astype(int).tolist())
