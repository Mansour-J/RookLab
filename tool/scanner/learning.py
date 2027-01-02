"""What train.py does. It is a file of its own because the processes that draw begin with that one, and need no PyTorch."""

import argparse
import copy
import math
import time
from pathlib import Path

import numpy as np
import torch
import torch.nn.functional as F

from artwork import prepare
from export import read_back
from nets import NETS, Step
from samples import FIND, Packs

CELL = 8
DEVICE = 'cuda' if torch.cuda.is_available() else 'cpu'
LAYOUT = torch.contiguous_format if DEVICE == 'cuda' else torch.channels_last


def fast():
    """A graphics card is quicker with half of the digits. Other processors are not."""
    return torch.autocast(DEVICE, torch.float16, enabled=DEVICE == 'cuda')


def to_device(pack):
    data = {name: torch.from_numpy(array).to(DEVICE, non_blocking=True) for name, array in pack.items()}
    for name in ('find', 'straighten', 'read'):
        # A processor is more than twice as fast if the colours of a pixel stay beside each other.
        data[name] = data[name].permute(0, 3, 1, 2).float().contiguous(memory_format=LAYOUT)
    return data


def recolour(x):
    """Other colours for each picture, which is quicker here than while drawing."""
    count = len(x)
    chance = torch.rand(count, device=x.device)
    order = torch.stack([torch.randperm(3, device=x.device) for _ in range(count)])
    order[chance > 0.2] = torch.arange(3, device=x.device)
    x = torch.gather(x, 1, order[:, :, None, None].expand_as(x))
    grey = x.mean(1, keepdim=True)
    strength = torch.where(chance < 0.5, torch.rand(count, device=x.device) * 1.5, torch.ones(count, device=x.device))
    x = grey + (x - grey) * strength[:, None, None, None]
    return (x * (1 + torch.randn(count, 3, 1, 1, device=x.device) * 0.06) + torch.randn(count, 3, 1, 1, device=x.device) * 6).clamp(0, 255)


def find_targets(boards, unclear, height, width):
    """For every cell: how near it is to the middle of a board, which board that is, and where not to learn."""
    ys, xs = torch.meshgrid(torch.arange(height, device=boards.device), torch.arange(width, device=boards.device), indexing='ij')
    centres = torch.stack([xs, ys], -1).float() * CELL + CELL / 2
    real = ~boards[:, :, 0, 0].isnan()
    safe = torch.nan_to_num(boards)
    middle = safe.mean(2)
    size = (safe - safe.roll(1, 2)).norm(dim=-1).mean(-1).clamp(min=1)
    away = (centres[None, None] - middle[:, :, None, None]).norm(dim=-1)
    spread = (size * 0.09).clamp(min=3)
    heat = torch.exp(-away ** 2 / (2 * spread[..., None, None] ** 2)) * real[..., None, None]
    nearest = heat.argmax(1)
    best = heat.amax(1)
    # Exactly one cell of each board is the middle.
    peak = torch.zeros_like(best, dtype=torch.bool)
    which, board = real.nonzero(as_tuple=True)
    column = (middle[which, board, 0] / CELL).long().clamp(0, width - 1)
    row = (middle[which, board, 1] / CELL).long().clamp(0, height - 1)
    peak[which, row, column] = True
    nearest[which, row, column] = board
    x, y = centres[..., 0], centres[..., 1]
    area = unclear[:, :, None, None]
    ignore = ((x >= area[..., 0]) & (x <= area[..., 2]) & (y >= area[..., 1]) & (y <= area[..., 3])).any(1)
    return centres, safe, size, nearest, best, peak, ignore & (best < 0.1)


def find_loss(out, data):
    heat, offsets = out[:, 0].float(), out[:, 1:].float()
    centres, boards, size, nearest, best, peak, ignore = find_targets(data['boards'], data['unclear'], *heat.shape[1:])
    chance = heat.sigmoid().clamp(1e-5, 1 - 1e-5)
    missed = -((1 - chance) ** 2 * chance.log())[peak].sum()
    wrong = -(((1 - best) ** 4) * chance ** 2 * (1 - chance).log())[~peak & ~ignore].sum()
    count = peak.sum().clamp(min=1)
    place = peak | (best > 0.5)
    batch, row, column = place.nonzero(as_tuple=True)
    board = nearest[batch, row, column]
    target = (boards[batch, board] - centres[row, column][:, None]) / 64
    found = offsets.permute(0, 2, 3, 1)[batch, row, column].view(-1, 4, 2)
    # With which corner it begins does not matter, because the last network says how the board is turned. If it had to be
    # the one at the top left, the network would not know what to say about a board that stands on its corner.
    error = torch.stack([(found - target.roll(i, 1)).abs().sum((1, 2)) for i in range(4)]).amin(0) * 64 / size[batch, board]
    corners = (error * best[batch, row, column]).sum() / best[batch, row, column].sum().clamp(min=1)
    return (missed + wrong) / count + corners * 2, {'heat': (missed + wrong) / count, 'corners': corners / 8}


def straighten_loss(out, data):
    error = (out.float() - data['corners'])
    return F.smooth_l1_loss(out.float(), data['corners'], beta=0.05) * 10, {'squares': error.norm(dim=-1).mean()}


def read_loss(out, data):
    squares, board = out[0].float(), out[1].float()
    pieces, marked = data['pieces'].long(), data['marked'].long()
    knows = pieces >= 0
    loss = F.cross_entropy(squares[..., :13][knows], pieces[knows], label_smoothing=0.01)
    # Few squares are marked, so without the weight the network would say that none ever is.
    marks = F.binary_cross_entropy_with_logits(squares[..., 13][knows], marked[knows].float(), pos_weight=squares.new_tensor(4.0))
    bottom, turns, is_board = data['bottom'].long(), data['turns'].long(), data['is_board'].float()
    below = F.binary_cross_entropy_with_logits(board[:, 0][bottom >= 0], bottom[bottom >= 0].float())
    turned = F.cross_entropy(board[:, 1:5][turns >= 0], turns[turns >= 0])
    is_one = F.binary_cross_entropy_with_logits(board[:, 5], is_board)
    with torch.no_grad():
        right = (squares[..., :13].argmax(-1) == pieces) | ~knows
        whole = right.all(1)[knows.any(1)].float().mean()
        each = right[knows].float().mean()
    return loss + marks + 0.2 * (below + is_one) + 0.1 * turned, {
        'pieces': loss, 'marks': marks, 'bottom': below, 'turns': turned, 'is board': is_one,
        'squares wrong': 1 - each, 'boards right': whole}


LOSSES = {'find': find_loss, 'straighten': straighten_loss, 'read': read_loss}


def measure(nets, packs):
    """What the losses are for pictures that are only there to measure."""
    sums = {}
    with torch.no_grad(), fast():
        for pack in packs:
            data = to_device(pack)
            for name, net in nets.items():
                _, values = LOSSES[name](net(data[name]), data)
                for key, value in values.items():
                    sums.setdefault(f'{name} {key}', []).append(float(value))
    return {key: float(np.nanmean(values)) for key, values in sums.items()}


def loosen(nets, packs):
    """In the file for the app the normalisation is a part of the weights. This looks at some samples to find out what it
    would be, and takes it out again. The networks say the same as before, but now they can learn."""
    seen = {}

    def look(step):
        def hook(module, inputs, output):
            values = output.double()
            seen.setdefault(step, []).append((values.mean((0, 2, 3)), (values ** 2).mean((0, 2, 3))))
        return step.conv.register_forward_hook(hook)
    hooks = [look(module) for net in nets.values() for module in net.modules() if isinstance(module, Step)]
    with torch.no_grad():
        for pack in packs:
            data = to_device(pack)
            for name, net in nets.items():
                net(data[name])
        for hook in hooks:
            hook.remove()
        for step, values in seen.items():
            mean, square = (torch.stack(it).mean(0) for it in zip(*values))
            spread = (square - mean ** 2).clamp(min=0)
            step.norm.running_mean.copy_(mean)
            step.norm.running_var.copy_(spread)
            step.norm.weight.copy_((spread + step.norm.eps).sqrt())
            step.norm.bias.add_(mean)


def main():
    options = argparse.ArgumentParser()
    options.add_argument('work')
    options.add_argument('--name', default='eyes')
    options.add_argument('--start', help='the name of another training to begin with, or a file for the app, such as assets/scanner/eyes.bin')
    options.add_argument('--nets', default='find,straighten,read')
    options.add_argument('--counts', default='8,24,32', help='samples for each network in one step')
    options.add_argument('--minutes', type=float, default=50)
    options.add_argument('--steps', type=int, default=18000, help='after how many the learning ends')
    options.add_argument('--rate', type=float, default=2e-3)
    options.add_argument('--workers', type=int, default=6)
    options.add_argument('--threads', type=int, default=4, help='for the learning, without a graphics card')
    options.add_argument('--seed', type=int, default=1)
    options = options.parse_args()
    torch.set_num_threads(options.threads)
    work = Path(options.work)
    prepare(work)
    counts = tuple(int(it) for it in options.counts.split(','))
    names = options.nets.split(',')
    torch.manual_seed(options.seed)
    torch.backends.cudnn.benchmark = True

    nets = {name: NETS[name]().to(DEVICE, memory_format=LAYOUT) for name in names}
    smooth = {name: copy.deepcopy(net).eval() for name, net in nets.items()}
    groups = []
    for net in nets.values():
        weights = [it for it in net.parameters() if it.ndim > 1]
        groups += [{'params': weights, 'weight_decay': 0.02}, {'params': [it for it in net.parameters() if it.ndim <= 1], 'weight_decay': 0}]
    learner = torch.optim.AdamW(groups, lr=options.rate, betas=(0.9, 0.98), fused=True)
    scaler = torch.amp.GradScaler(DEVICE, enabled=DEVICE == 'cuda')
    file, step, spent, folded = work / f'{options.name}.pt', 0, 0.0, False
    # What does not learn now stays as it was, so that the file always has all networks there are.
    others = {}
    if file.exists():
        state = torch.load(file, map_location=DEVICE, weights_only=True)
        for name in names:
            nets[name].load_state_dict(state['nets'][name])
            smooth[name].load_state_dict(state['smooth'][name])
        learner.load_state_dict(state['learner'])
        scaler.load_state_dict(state['scaler'])
        step, spent = state['step'], state['spent']
        others = state['smooth']
        print('Going on at step', step, flush=True)
    elif options.start and options.start.endswith('.bin'):
        folded = True
        for name, net in read_back(options.start).items():
            others[name] = net.state_dict()
            if name in names:
                nets[name].load_state_dict(net.state_dict())
    elif options.start:
        state = torch.load(work / f'{options.start}.pt', map_location=DEVICE, weights_only=True)
        others = state['smooth']
        for name in names:
            shapes = {key: it.shape for key, it in nets[name].state_dict().items()}
            if shapes != {key: it.shape for key, it in state['smooth'][name].items()}:
                print(name, 'has another size now, and begins anew')
                continue
            nets[name].load_state_dict(state['smooth'][name])
            smooth[name].load_state_dict(state['smooth'][name])

    tune = work / 'tune.pt'
    if not tune.exists():
        packs = Packs(str(work), 'tune', (16, 32, 64), options.workers, 99)
        torch.save([{key: torch.from_numpy(it) for key, it in packs.next().items()} for _ in range(20)], tune)
        packs.close()
    tune = [{key: it.numpy() for key, it in pack.items()} for pack in torch.load(tune, weights_only=True)]

    packs = Packs(str(work), 'train', counts, options.workers, options.seed * 100 + step // 100)
    if folded:
        for net in nets.values():
            net.eval()
        loosen(nets, [packs.next() for _ in range(12)])
        for name, net in nets.items():
            net.train()
            smooth[name].load_state_dict(net.state_dict())
    began, saved, sums = time.time(), time.time(), {}
    first = step

    def save():
        new = file.with_suffix('.new')
        now = others | {name: net.state_dict() for name, net in smooth.items()}
        torch.save({'nets': {name: net.state_dict() for name, net in nets.items()},
                    'smooth': {name: now[name] for name in NETS if name in now},
                    'learner': learner.state_dict(), 'scaler': scaler.state_dict(), 'step': step,
                    'spent': spent + time.time() - began}, new)
        new.replace(file)

    while step < options.steps and time.time() - began < options.minutes * 60:
        data = to_device(packs.next())
        rate = options.rate * min(1, (step + 1) / 300) * (0.5 + 0.5 * math.cos(math.pi * step / options.steps)) + 1e-6
        for group in learner.param_groups:
            group['lr'] = rate
        learner.zero_grad(set_to_none=True)
        for name, net in nets.items():
            if not len(data[name]):
                continue
            x = recolour(data[name])
            with fast():
                out = net(x)
            loss, values = LOSSES[name](out, data)
            scaler.scale(loss).backward()
            for key, value in values.items():
                sums.setdefault(f'{name} {key}', []).append(value.detach())
        scaler.unscale_(learner)
        for net in nets.values():
            torch.nn.utils.clip_grad_norm_(net.parameters(), 5)
        scaler.step(learner)
        scaler.update()
        step += 1
        keep = min(0.999, (step + 1) / (step + 20))
        with torch.no_grad():
            for name, net in nets.items():
                for old, new in zip(smooth[name].state_dict().values(), net.state_dict().values()):
                    if old.dtype.is_floating_point:
                        old.lerp_(new, 1 - keep)
                    else:
                        old.copy_(new)
        if step % 200 == 0:
            line = ', '.join(f'{key} {torch.stack(it).nanmean():.4f}' for key, it in sums.items())
            print(f'{step} ({(step - first) / (time.time() - began):.1f}/s): {line}', flush=True)
            sums = {}
        if time.time() - saved > 180:
            save()
            saved = time.time()
        if step % 1000 == 0:
            print('   unseen:', ', '.join(f'{key} {value:.4f}' for key, value in measure(smooth, tune).items()), flush=True)
    save()
    print('   unseen:', ', '.join(f'{key} {value:.4f}' for key, value in measure(smooth, tune).items()))
    print('Done after', step, 'steps', flush=True)
    packs.close()

