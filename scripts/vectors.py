"""Generate deterministic, lane-zero-first simulation data."""
import random
import sys
from matmul_model import matmul

n = int(sys.argv[1])
rng = random.Random(42)

def pack(row, width):
    mask = (1 << width) - 1
    return format(sum((x & mask) << (width*i) for i,x in enumerate(row)), 'x')

def matrix(rows, percent):
    def value():
        if rng.randrange(100) < percent:
            return 0
        return rng.choice([-128, 127, -1, 1, rng.randint(1,127), rng.randint(-128,-1)])
    return [[value() for _ in range(n)] for _ in range(rows)]

def emit(f, a, w):
    y, _ = matmul(a, w)
    counts = [matmul(a,w,mode)[1]['skipped_macs'] for mode in ('V0','V1','V2')]
    print(len(a), *counts, file=f)
    for row in reversed(w):
        print(pack(row,8), file=f)
    for inputs,outputs in zip(a,y):
        print(pack(inputs,8), pack(outputs,32), pack([max(0,x) for x in outputs],32), file=f)

with open(f'build/vectors{n}.txt','w') as f:
    eye = [[int(i==j) for j in range(n)] for i in range(n)]
    emit(f, [[-128,0,1,127]*(n//4) for _ in range(n)],eye)
    # Exercise the peak and half-peak ReLU bits in every output lane.
    # A single weight tile keeps the existing tile count and random sequence.
    peak = [-128] * n
    half_peak = [-128] * (n // 2) + [0] * (n - n // 2)
    emit(f, [peak, half_peak], [[-128]*n for _ in range(n)])
    emit(f, [[-128]*n], [[127]*n for _ in range(n)])
    for p in (0,25,50,75,90,100):
        for q in (0,25,50,75,90,100):
            for rows in (1,4,19):
                emit(f,matrix(rows,p),matrix(n,q))
