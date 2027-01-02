"""Functional bins for the full array and reset simulations. No dependencies."""
from collections import Counter
from itertools import product
from pathlib import Path
import sys

STATES = ['IDLE', 'LOAD', 'RUN', 'DRAIN']
MODES = ['V0', 'V1', 'V2', '11->V0']
VALUES = ['min', 'negative', 'zero', 'positive', 'max']


def category(byte):
    if byte == 128:
        return 'min'
    if byte == 127:
        return 'max'
    if byte == 0:
        return 'zero'
    return 'negative' if byte > 128 else 'positive'


def lanes(word, n, width):
    value = int(word, 16)
    return [(value >> (i*width)) & ((1 << width)-1) for i in range(n)]


def sample(n):
    hits = Counter()
    for source in ('array', 'reset'):
        previous = None
        with open(f'build/{source}{n}.events') as stream:
            for line in stream:
                event, *data = line.split()
                if event == 'reset':
                    if source == 'reset' and previous in STATES[1:]:
                        hits['reset', previous] += 1
                    previous = None
                elif event == 'state':
                    state = STATES[int(data[0])]
                    if source == 'array' and previous and previous != state:
                        hits['transition', previous+'->'+state] += 1
                    previous = state
                elif source == 'reset':
                    continue  # Aborted transactions cannot fill normal workload bins.
                elif event == 'start':
                    request = int(data[0])
                    mode = MODES[request]
                    weights = []
                elif event == 'w':
                    # First accepted beat holds the bottom row of W.
                    weights.insert(0, [category(x) for x in lanes(data[0], n, 8)])
                elif event == 'a':
                    if len(weights) != n or int(data[0]) != (0 if request == 3 else request):
                        raise ValueError('Missing weights or incorrect latched mode')
                    # Reconstruct A[i,k] x W[k,j] pairs, including skipped MACs.
                    for a, row in zip(lanes(data[1], n, 8), weights):
                        act = category(a)
                        for weight in row:
                            hits['mode/activation/weight', f'{mode}/{act}/{weight}'] += 1
                elif event == 'stall':
                    hits['stall', 'last' if int(data[0]) else 'ordinary'] += 1
                elif event == 'y':
                    hits['transfer', 'last' if int(data[0]) else 'ordinary'] += 1
                    for raw, out in zip(lanes(data[1], n, 32), lanes(data[2], n, 32)):
                        signed = raw - (1 << 32) if raw >> 31 else raw
                        if out != max(0, signed):
                            raise ValueError('Incorrect ReLU output')
                        sign = 'negative' if signed < 0 else 'positive' if signed else 'zero'
                        hits['ReLU', sign] += 1
    return hits


def report(n, hits):
    groups = {
        'mode/activation/weight': ['/'.join(p) for p in product(MODES, VALUES, VALUES)],
        'transition': [s+'->'+STATES[(i+1)%4] for i, s in enumerate(STATES)],
        'stall': ['ordinary', 'last'],
        'transfer': ['ordinary', 'last'],
        'ReLU': ['negative', 'zero', 'positive'],
        'reset': STATES[1:],
    }
    path = Path(f'results/simulation/coverage{n}.csv')
    total = missed = 0
    with path.open('w') as out:
        print('group,bin,hits', file=out)
        for group, bins in groups.items():
            missing = []
            for name in bins:
                count = hits[group, name]
                print(group, name, count, sep=',', file=out)
                if not count:
                    missing.append(name)
            print(f'{group}: {len(bins)-len(missing)}/{len(bins)}')
            for name in missing:
                print(f'MISS {group} {name}')
            total += len(bins)
            missed += len(missing)
    print(f'Functional coverage N={n}: {total-missed}/{total} bins ({path})')
    if missed:
        raise SystemExit(1)


if __name__ == '__main__':
    size = int(sys.argv[1])
    report(size, sample(size))
