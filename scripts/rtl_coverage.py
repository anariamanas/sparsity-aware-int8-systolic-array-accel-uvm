"""Merge Verilator 5.032 Coverage-3 counters for one array size, RTL only."""
import csv
from collections import Counter
from pathlib import Path
import sys


def read_points(path, *, keep_instance=False):
    counts = Counter()
    with path.open(encoding="utf-8") as stream:
        if stream.readline().strip() != "# SystemC::Coverage-3":
            raise ValueError(f"Unexpected coverage format in {path}")
        for record in stream:
            body, hits = record.rstrip().rsplit("' ", 1)
            tags = dict(field.split("\x02", 1) for field in body.split("\x01")[1:])
            source = Path(tags["f"])
            if "rtl" not in source.parts:
                continue
            kind, module = tags["page"].split("/", 1)
            if kind not in ("v_line", "v_branch", "v_toggle"):
                continue
            # Combine identical module points across testbench hierarchies.
            # Parameter variants remain distinct. A hit means at least one event.
            key = (kind[2:], str(source), int(tags["l"]), int(tags["n"]),
                   module, tags.get("o", ""), tags.get("S", ""))
            if keep_instance:
                key += (tags["h"],)
            counts[key] += int(hits)
    if {key[0] for key in counts} != {"line", "branch", "toggle"}:
        raise ValueError(f"Missing RTL coverage categories in {path}")
    return counts


def main(size):
    build = Path(f"build/rtl{size}")
    output = Path(f"results/rtl{size}")
    array = read_points(build / "array.dat")
    reset = read_points(build / "reset.dat")
    if array.keys() != reset.keys():
        raise ValueError("Different RTL points in array and reset runs. Rebuild both.")
    # Counter addition discards zero entries. Retain them for gap analysis.
    totals = {point: array[point] + reset[point] for point in array}
    output.mkdir(exist_ok=True, parents=True)
    header = ["type", "file", "line", "column", "module", "point",
              "source_lines", "array_hits", "reset_hits", "total_hits"]
    for filename in ("points.csv", "uncovered.csv"):
        with (output / filename).open("w", newline="") as stream:
            writer = csv.writer(stream)
            writer.writerow(header)
            for point in sorted(totals):
                if filename == "points.csv" or totals[point] == 0:
                    writer.writerow([*point, array[point], reset[point], totals[point]])
    lines = [f"RTL N={size} (array + reset, threshold 1 hit)"]
    for kind in ("line", "branch", "toggle"):
        values = [count for key, count in totals.items() if key[0] == kind]
        hit = sum(count > 0 for count in values)
        lines.append(f"{kind} points: {hit}/{len(values)} ({100*hit/len(values):.2f}%)")
    summary = "\n".join(lines) + "\n"
    (output / "summary.txt").write_text(summary)
    print(summary, end="")


if __name__ == "__main__":
    main(int(sys.argv[1]))
