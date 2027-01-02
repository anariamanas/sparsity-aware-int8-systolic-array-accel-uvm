"""Merge observed job records within one size and one regression directory."""
import csv
import sys
from collections import Counter
from itertools import product
from pathlib import Path

PROFILES = ("dense", "mixed", "zero")
CORNERS = (-128, -1, 0, 1, 127)


def plan():
    bins = {}
    for mode, relu, w, a in product(range(3), range(2), PROFILES, PROFILES):
        bins[f"mode{mode}_relu{relu}_w_{w}_a_{a}"] = 0
    for stream, value in product(("weight", "activation"), CORNERS):
        bins[f"{stream}_{value}"] = 0
    for label in ("rows_1", "rows_2_15", "rows_16", "no_stall", "ordinary_stall",
                  "last_stall", "raw_neg", "raw_zero", "raw_pos", "relu_zero",
                  "relu_pos", "skip_none", "skip_partial", "skip_all"):
        bins[label] = 0
    return bins


def profile(count, size):
    if not 0 <= count <= size:
        raise ValueError("Invalid zero count")
    return "zero" if count == size else "dense" if count == 0 else "mixed"


def measure(path, size, expected):
    hits = Counter()
    jobs = 0
    for line in path.read_text().splitlines():
        if not line.startswith("COV_JOB,"):
            continue
        n, cfg, rows, wz, az, wm, am, signs, stalls, last, skips = map(int, line.split(",")[1:])
        mode, relu = cfg & 3, cfg >> 2
        if n != size or mode > 2 or relu not in (0, 1) or not 1 <= rows <= 16:
            raise ValueError(f"Invalid configuration in {path}: {line}")
        if not 0 <= last <= stalls or not 1 <= signs <= 7 or (relu and signs & 1):
            raise ValueError(f"Invalid output in {path}: {line}")
        if not 0 <= skips <= n*n*rows or (mode == 0 and skips):
            raise ValueError(f"Invalid skip count in {path}: {line}")
        w, a = profile(wz, n*n), profile(az, n*rows)
        hits[f"mode{mode}_relu{relu}_w_{w}_a_{a}"] += 1
        for stream, mask in (("weight", wm), ("activation", am)):
            for bit, value in enumerate(CORNERS):
                if mask & (1 << bit):
                    hits[f"{stream}_{value}"] += 1
        hits["rows_1" if rows == 1 else "rows_16" if rows == 16 else "rows_2_15"] += 1
        hits["no_stall"] += stalls == 0
        hits["ordinary_stall"] += stalls > last
        hits["last_stall"] += last > 0
        for bit, name in enumerate(("neg", "zero", "pos")):
            if signs & (1 << bit):
                hits[("relu_" if relu else "raw_") + name] += 1
        hits["skip_none" if skips == 0 else "skip_all" if skips == n*n*rows else "skip_partial"] += 1
        jobs += 1
    if jobs != expected:
        raise ValueError(f"{path}: expected {expected} records, got {jobs}")
    return hits


def main():
    folder, size = Path(sys.argv[1]), int(sys.argv[2])
    directed = measure(folder / "coverage.log", size, 54)
    seeded = Counter()
    logs = sorted(folder.glob("random-*.log"))
    if not logs:
        raise ValueError("No seed logs")
    for path in logs:
        seeded.update(measure(path, size, 36))
    bins = plan()
    missing = []
    report = folder / "coverage.csv"
    with report.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(("bin", "directed", "seeded", "total"))
        for name in bins:
            total = directed[name] + seeded[name]
            writer.writerow((name, directed[name], seeded[name], total))
            if not total:
                missing.append(name)
    print(f"UVM coverage N={size} bins={len(bins)-len(missing)}/{len(bins)} "
          f"jobs={54+36*len(logs)} report={report}")
    for name in missing:
        print("MISS", name)
    return int(bool(missing))


if __name__ == "__main__":
    sys.exit(main())
