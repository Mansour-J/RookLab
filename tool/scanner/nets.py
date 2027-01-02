"""The three networks. lib/scanner/network.dart does the same in Dart, so only the few kinds of layers that it knows may
be used here."""

import torch
import torch.nn.functional as F
from torch import nn


class Step(nn.Module):
    """A convolution with its normalisation, which becomes a part of the weights when the network is written down."""

    def __init__(self, inputs, outputs, size=1, stride=1, groups=1, active=True):
        super().__init__()
        padding = 0 if size == stride else size // 2
        self.conv = nn.Conv2d(inputs, outputs, size, stride, padding, groups=groups, bias=False)
        self.norm = nn.BatchNorm2d(outputs)
        self.active = active

    def forward(self, x):
        x = self.norm(self.conv(x))
        return F.relu(x) if self.active else x


class Mix(nn.Module):
    """Looks around in every channel on its own, and then at all channels in every place."""

    def __init__(self, width, size=3, wider=2):
        super().__init__()
        self.around = Step(width, width, size, groups=width, active=False)
        self.widen = Step(width, width * wider)
        self.narrow = Step(width * wider, width, active=False)

    def forward(self, x):
        return x + self.narrow(self.widen(self.around(x)))


def mixes(count, width, size=3):
    return nn.Sequential(*[Mix(width, size) for _ in range(count)])


class Attend(nn.Module):
    """Lets every square look at all others: what stands there says a lot about what the shapes mean."""

    def __init__(self, width, heads):
        super().__init__()
        self.heads = heads
        self.norm1, self.norm2 = nn.LayerNorm(width), nn.LayerNorm(width)
        self.ask = nn.Linear(width, 3 * width)
        self.join = nn.Linear(width, width)
        self.widen = nn.Linear(width, 2 * width)
        self.narrow = nn.Linear(2 * width, width)

    def forward(self, x):
        batch, count, width = x.shape
        q, k, v = self.ask(self.norm1(x)).view(batch, count, 3, self.heads, -1).permute(2, 0, 3, 1, 4)
        seen = F.scaled_dot_product_attention(q, k, v)
        x = x + self.join(seen.transpose(1, 2).reshape(batch, count, width))
        return x + self.narrow(F.relu(self.widen(self.norm2(x))))


class Find(nn.Module):
    """Says for every place of 8 x 8 pixels whether the middle of a board is there, and where its corners are."""

    def __init__(self):
        super().__init__()
        self.start = nn.Sequential(Step(3, 16, 3, 2), Step(16, 32, 2, 2), mixes(1, 32))
        self.down8 = nn.Sequential(Step(32, 64, 2, 2), mixes(3, 64))
        self.down16 = nn.Sequential(Step(64, 96, 2, 2), mixes(3, 96, 5))
        self.down32 = nn.Sequential(Step(96, 128, 2, 2), mixes(4, 128, 7))
        self.up16, self.mix16 = Step(128, 96, active=False), mixes(1, 96, 5)
        self.up8, self.mix8 = Step(96, 64, active=False), mixes(2, 64, 5)
        self.out = nn.Conv2d(64, 9, 1)
        nn.init.constant_(self.out.bias[:1], -4)

    def forward(self, x):
        a = self.down8(self.start(x / 64 - 2))
        b = self.down16(a)
        c = self.down32(b)
        b = self.mix16(b + F.interpolate(self.up16(c), scale_factor=2))
        a = self.mix8(a + F.interpolate(self.up8(b), scale_factor=2))
        return self.out(a)


class Straighten(nn.Module):
    """Says how far the corners of a board are from where somebody thought that they are, in squares."""

    def __init__(self):
        super().__init__()
        self.body = nn.Sequential(
            Step(3, 16, 3, 2), Step(16, 32, 2, 2), mixes(2, 32), Step(32, 64, 2, 2), mixes(3, 64, 5),
            Step(64, 96, 2, 2), mixes(3, 96, 5), Step(96, 16))
        self.out = nn.Linear(1600, 8)

    def forward(self, x):
        x = self.body(even(x))
        return self.out(x.permute(0, 2, 3, 1).flatten(1)).view(-1, 4, 2)


class Read(nn.Module):
    """Says what is on each square, and what kind of board it is."""

    def __init__(self, width=224, half=80):
        super().__init__()
        self.body = nn.Sequential(
            Step(3, 16, 3, 2), Step(16, 32, 2, 2), mixes(2, 32), Step(32, half, 2, 2), mixes(3, half),
            Step(half, 2 * half, 2, 2), mixes(4, 2 * half), Step(2 * half, width, 2, 2), mixes(1, width))
        self.place = nn.Parameter(torch.randn(100, width) * 0.02)
        self.attend = nn.Sequential(Attend(width, width // 32), Attend(width, width // 32))
        self.norm = nn.LayerNorm(width)
        # The thirteen things that can be on a square, and whether it is marked.
        self.squares = nn.Linear(width, 14)
        # Black at the bottom, the four ways in which the picture can be turned, and whether it is a board at all.
        self.board = nn.Linear(width, 6)

    def forward(self, x):
        return self.look(x)[:2]

    def look(self, x):
        """Also what it has of each square before the squares look at each other. Pieces that look alike have about the
        same there."""
        shapes = self.body(even(x)).permute(0, 2, 3, 1).flatten(1, 2)
        x = self.norm(self.attend(shapes + self.place))
        return self.squares(_inner(x)), self.board(x.mean(1)), _inner(shapes)


def _inner(x):
    """Without the squares around the board."""
    return x.view(-1, 10, 10, x.shape[-1])[:, 1:9, 1:9].flatten(1, 2)


def even(x):
    """Brings dark and pale pictures to the same brightness and contrast."""
    return (x - x.mean((1, 2, 3), keepdim=True)) / (x.std((1, 2, 3), keepdim=True, correction=0) + 8)


NETS = {'find': Find, 'straighten': Straighten, 'read': Read}
# How large the last one was in `eyesVersion` 1, to compare that with later ones.
SMALLER = {'width': 192, 'half': 64}

if __name__ == '__main__':
    shapes = {'find': 384, 'straighten': 160, 'read': 320}
    for name, kind in NETS.items():
        net, total = kind().eval(), 0

        def count(module, inputs, output):
            global total
            if isinstance(module, nn.Conv2d):
                total += output.shape[2] * output.shape[3] * module.weight.numel()
            elif isinstance(module, nn.Linear):
                total += inputs[0].numel() // module.in_features * module.weight.numel()
        for module in net.modules():
            module.register_forward_hook(count)
        net(torch.zeros(1, 3, shapes[name], shapes[name]))
        print(name, f'{sum(it.numel() for it in net.parameters()) / 1e6:.2f} M weights, {total / 1e6:.0f} M multiplications')
