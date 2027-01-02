"""Writes the networks to the file that the app reads.

    python tool/scanner/export.py <folder for the work> --name first

The weights become whole numbers from -127 to 127, with one scale for each output, which makes the file a quarter as
large. lib/scanner/network.dart reads the layers in the same order.
"""

import argparse
from pathlib import Path

import numpy as np
import torch
from torch import nn

from artwork import REPOSITORY
from nets import NETS, SMALLER, Step


def rounded(table):
    """A table with one row for each output as small whole numbers, and their scales."""
    scale = np.maximum(np.abs(table).max(1), 1e-12) / 127
    return np.round(table / scale[:, None]).astype(np.int8), scale.astype('<f4')


class Writer:
    def __init__(self):
        self.parts = []

    def numbers(self, values):
        self.parts.append(np.asarray(values, '<f4').tobytes())

    def table(self, table):
        whole, scale = rounded(table)
        self.parts += [part for row, by in zip(whole, scale) for part in (by.tobytes(), row.tobytes())]

    def matrix(self, weights, bias):
        """[weights] has the outputs first, then the rows and columns that are looked at, and then the inputs."""
        outputs = -len(weights) % 4
        weights = np.pad(weights, [(0, outputs), (0, 0), (0, 0), (0, -weights.shape[3] % 4)])
        self.table(weights.reshape(len(weights), -1))
        self.numbers(np.pad(bias, (0, outputs)))

    def step(self, step):
        # The normalisation is a part of the weights from now on.
        norm = step.norm
        scale = (norm.weight / torch.sqrt(norm.running_var + norm.eps)).numpy()
        weights = step.conv.weight.numpy() * scale[:, None, None, None]
        bias = (norm.bias - norm.running_mean * torch.from_numpy(scale)).numpy()
        if step.conv.groups > 1:
            self.table(weights.reshape(len(weights), -1))
            self.numbers(bias)
        else:
            self.matrix(weights.transpose(0, 2, 3, 1), bias)

    def write(self, module):
        if isinstance(module, Step):
            self.step(module)
        elif isinstance(module, nn.Conv2d):
            self.matrix(module.weight.numpy().transpose(0, 2, 3, 1), module.bias.numpy())
        elif isinstance(module, nn.Linear):
            self.matrix(module.weight.numpy()[:, None, None], module.bias.numpy())
        elif isinstance(module, nn.LayerNorm):
            self.numbers(module.weight.numpy())
            self.numbers(module.bias.numpy())
        else:
            for name, child in module.named_children():
                if name == 'attend':
                    self.numbers(module.place.numpy().ravel())
                self.write(child)


class Reader:
    """Reads what [Writer] has written, in the same order."""

    def __init__(self, data):
        self.data, self.at = data, 0

    def numbers(self, count, kind='<f4'):
        result = np.frombuffer(self.data, kind, count, self.at)
        self.at += result.nbytes
        return torch.from_numpy(result.astype(np.float32))

    def table(self, rows, columns):
        return torch.stack([self.numbers(1) * self.numbers(columns, np.int8) for _ in range(rows)])

    def matrix(self, module, shape):
        """Without what was added so that there are always four at a time."""
        outputs, inputs, rows, columns = shape
        table = self.table(outputs + -outputs % 4, rows * columns * (inputs + -inputs % 4))
        weights = table.view(len(table), rows, columns, -1)[:outputs, :, :, :inputs].permute(0, 3, 1, 2)
        module.weight.copy_(weights.reshape(module.weight.shape))
        return self.numbers(len(table))[:outputs]

    def step(self, step):
        # The normalisation is in the weights already, so nothing is left for it to do but to add something.
        norm, shape = step.norm, step.conv.weight.shape
        norm.running_mean.zero_()
        norm.running_var.fill_(1 - norm.eps)
        norm.weight.fill_(1)
        if step.conv.groups > 1:
            step.conv.weight.copy_(self.table(shape[0], shape[2] * shape[3]).view(shape))
            norm.bias.copy_(self.numbers(shape[0]))
        else:
            norm.bias.copy_(self.matrix(step.conv, shape))

    def read(self, module):
        if isinstance(module, Step):
            self.step(module)
        elif isinstance(module, nn.Conv2d):
            module.bias.copy_(self.matrix(module, module.weight.shape))
        elif isinstance(module, nn.Linear):
            module.bias.copy_(self.matrix(module, (*module.weight.shape, 1, 1)))
        elif isinstance(module, nn.LayerNorm):
            module.weight.copy_(self.numbers(len(module.weight)))
            module.bias.copy_(self.numbers(len(module.bias)))
        else:
            for name, child in module.named_children():
                if name == 'attend':
                    module.place.copy_(self.numbers(module.place.numel()).view(module.place.shape))
                self.read(child)


def read_back(file):
    """The networks in a file for the app. That is all one needs to measure them, or to let them learn further."""
    data = Path(file).read_bytes()
    for sizes in ({}, SMALLER):
        nets = {name: kind(**sizes if name == 'read' else {}).eval() for name, kind in NETS.items()}
        reader = Reader(data)
        try:
            with torch.no_grad():
                for net in nets.values():
                    reader.read(net)
        except ValueError:
            continue
        if reader.at == len(data):
            return nets
    raise ValueError(f'{file} has other networks than these')


def load(work, name, whole=False):
    """The trained networks. With [whole], with the weights as they are in the app. The name can also be a file that
    the app reads, such as assets/scanner/eyes.bin."""
    if name.endswith('.bin'):
        return read_back(name)
    state = torch.load(Path(work) / f'{name}.pt', map_location='cpu', weights_only=True)['smooth']
    nets = {}
    for kind, weights in state.items():
        net = NETS[kind]().eval()
        net.load_state_dict(weights)
        if whole:
            with torch.no_grad():
                for module in net.modules():
                    if isinstance(module, (nn.Conv2d, nn.Linear)):
                        rows = module.weight.numpy().reshape(len(module.weight), -1)
                        table, scale = rounded(rows)
                        module.weight.copy_(torch.from_numpy((table * scale[:, None]).reshape(module.weight.shape)))
        nets[kind] = net
    return nets


if __name__ == '__main__':
    options = argparse.ArgumentParser()
    options.add_argument('work')
    options.add_argument('--name', default='eyes')
    options = options.parse_args()
    writer = Writer()
    with torch.no_grad():
        for net in load(options.work, options.name).values():
            writer.write(net)
    file = REPOSITORY / 'assets/scanner/eyes.bin'
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_bytes(b''.join(writer.parts))
    print(f'{file.stat().st_size / 1e6:.2f} MB')
