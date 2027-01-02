"""Standalone PE coverage for each parameter setting in pe_sparse_tb."""
import csv
from pathlib import Path
from rtl_coverage import read_points

MODES = {"dut_dense": 0, "dut_weight": 1, "dut_runtime": 2}
KINDS = ("line", "branch", "toggle")


def report(data, output):
    groups = {mode: {} for mode in MODES.values()}
    for point, hits in read_points(data, keep_instance=True).items():
        if Path(point[1]).name != "pe_sparse.v":
            continue
        instance = point[-1].split(".")[-1]
        if instance not in MODES:
            raise ValueError(f"Unexpected PE instance {point[-1]}")
        groups[MODES[instance]][point] = hits

    lines = ["Standalone PE coverage (minimum 1 hit, no exclusions)"]
    rows = []
    for mode, points in groups.items():
        lines.append(f"COMPILE_MODE={mode}")
        for kind in KINDS:
            values = [hits for key, hits in points.items() if key[0] == kind]
            if not values:
                raise ValueError(f"Missing {kind} points for COMPILE_MODE={mode}")
            hit = sum(count > 0 for count in values)
            lines.append(f"  {kind}: {hit}/{len(values)} ({100*hit/len(values):.2f}%)")
        rows.extend((mode, *key, hits) for key, hits in sorted(points.items()))

    output.mkdir(parents=True, exist_ok=True)
    for name in ("points.csv", "uncovered.csv"):
        with (output / name).open("w", newline="") as stream:
            writer = csv.writer(stream)
            writer.writerow(["compile_mode", "type", "file", "line", "column",
                             "module", "point", "source_lines", "instance", "hits"])
            writer.writerows(row for row in rows if name == "points.csv" or row[-1] == 0)
    summary = "\n".join(lines) + "\n"
    (output / "summary.txt").write_text(summary)
    print(summary, end="")


if __name__ == "__main__":
    report(Path("build/pe_cov/pe.dat"), Path("results/pe_coverage"))
