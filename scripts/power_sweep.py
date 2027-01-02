"""Run from repo root. Pilot by default. Use --sweep after reviewing annotation."""
import argparse
import csv
from pathlib import Path
import random
import re
import shutil
import subprocess
import tempfile
from matmul_model import matmul

ROOT = Path(__file__).resolve().parents[1]
TCL = ROOT / "syn/vivado/scripts"
PART = "xc7a100tcsg324-1"


def workload(n, pct):
    # Exact global density across ten tiles, nested zero masks as pct rises.
    def matrices(rows, seed):
        rng = random.Random(seed)
        length = 10 * rows * n
        values = [rng.choice(range(-128, 0)) if rng.randrange(2) else
                  rng.randint(1, 127) for _ in range(length)]
        order = list(range(length))
        rng.shuffle(order)
        for index in order[:length*pct//100]:
            values[index] = 0
        data = [values[i:i+n] for i in range(0, length, n)]
        return [data[i:i+rows] for i in range(0, len(data), rows)]

    def pack(row, bits):
        return format(sum((x & ((1 << bits)-1)) << (i*bits)
                          for i, x in enumerate(row)), 'x')

    lines, totals = [], [0]*3
    for a, w in zip(matrices(64, 711), matrices(n, 913)):
        y, _ = matmul(a, w)
        counts = [matmul(a, w, f"V{m}")[1]["skipped_macs"] for m in range(3)]
        totals = [x+y for x,y in zip(totals, counts)]
        lines.append(" ".join(map(str, counts)))
        lines.extend(pack(row, 8) for row in reversed(w))
        for inputs, outputs in zip(a, y):
            lines.append(" ".join((pack(inputs, 8), pack(outputs, 32),
                                   pack([max(0,x) for x in outputs], 32))))
    return "\n".join(lines)+"\n", totals


def checkpoint(n):
    pattern = f"results/vivado/{PART}/impl-explore-*/{n}x{n}/summary.txt"
    matches = []
    for report in ROOT.glob(("results/valid-trial-*/" if n == 8 else "") + pattern):
        dcp = report.with_name("routed.dcp")
        slack = "0.182" if n == 8 else "0.257"
        if not dcp.is_file() or not re.search(r"(?m)^\s*"+re.escape(slack)+r"\s+0\.000\s+0\s+", report.read_text()):
            continue
        if n == 8:
            trial = report.parents[5]
            files = ["rtl/processing_element/pe_sparse.v", "rtl/systolic_array/delay_line.v",
                     "rtl/systolic_array/systolic_array.v"]
            if any(not (trial/f).exists() or (trial/f).read_bytes() != (ROOT/f).read_bytes()
                   for f in files):
                continue
        matches.append(dcp)
    if len(matches) != 1:
        raise SystemExit(f"Expected one matching routed checkpoint for N={n}, found {matches}")
    return matches[0]


def run(folder, name, *args):
    log = folder / (name+".txt")
    with log.open("w") as out:
        status = subprocess.call(list(map(str,args)), cwd=folder, stdout=out, stderr=subprocess.STDOUT)
    text = log.read_text(errors="replace")
    if status:
        raise SystemExit(text[-1800:]+f"\nSee {log}")
    return text


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--size", type=int, choices=(4,8), default=8)
    parser.add_argument("--sweep", action="store_true")
    args = parser.parse_args()
    n = args.size
    dcp = checkpoint(n)
    for tool in ("xvlog","xelab","xsim","vivado"):
        if not shutil.which(tool):
            raise SystemExit(f"Missing {tool}. Source the Vivado settings first.")
    glbl = Path(shutil.which("xsim")).parents[1]/"data/verilog/src/glbl.v"
    if not glbl.is_file():
        raise SystemExit(f"Cannot find {glbl}")
    work = Path(tempfile.mkdtemp(prefix=f"power{n}-", dir=ROOT/"results"))
    print("Checkpoint", dcp, "\nReports", work, flush=True)
    (work/"checkpoint.txt").write_text(str(dcp)+"\n")
    vivado = ["vivado","-mode","batch","-nolog","-nojournal","-source",
              TCL/"power.tcl","-tclargs",dcp,str(n)]
    run(work, "export", *vivado, "export")
    run(work,"compile", "xvlog", "design.v", glbl)
    run(work,"bench","xvlog","-sv","-d",f"ARRAY_SIZE={n}",ROOT/"tb/power_tb.sv")
    run(work,"elaborate","xelab","-debug","typical","-L","unisims_ver","-L","unimacro_ver",
        "-L","secureip","work.power_tb","work.glbl","-s","power_sim")
    with (work/"summary.csv").open("w", newline="") as output:
        writer = csv.writer(output)
        writer.writerow(["N","zeros_pct_each","mode","logical_macs","skips","dynamic_W",
                         "matched_nets","total_nets","annotation_status"])
        for pct in (range(0,100,10) if args.sweep else [50]):
            data, skips = workload(n, pct)
            duration = None
            for m in range(3):
                tag = f"p{pct:02d}_V{m}"
                dest = work/tag
                dest.mkdir()
                (work/"stim.txt").write_text(str(m)+"\n"+data)
                text = run(work,tag+"_sim","xsim","power_sim","-onfinish","stop",
                           "-tclbatch",TCL/"capture.tcl")
                if f"POWER_PASS N={n} V{m} rows=640 skips={skips[m]}" not in text:
                    raise SystemExit(f"Simulation failed. Inspect {work}/{tag}_sim.txt")
                saif = dest/"activity.saif"
                (work/"activity.saif").rename(saif)
                header = saif.read_bytes()[:65536]
                match = re.search(rb'\(DURATION\s+([0-9.]+)', header)
                if not match or float(match[1]) <= 0 or (duration and match[1]!=duration):
                    raise SystemExit(f"Missing or inconsistent SAIF duration in {saif}")
                duration = match[1]
                estimate = run(dest,"estimate",*vivado,"estimate")
                counts = re.search(r"Design nets matched\s*=\s*(\d+)\s+of\s+(\d+)", estimate, re.I)
                if not counts:
                    raise SystemExit(f"Missing SAIF match count. Inspect {dest}/estimate.txt")
                matched, total = map(int, counts.groups())
                report = (dest/"power.rpt").read_text(errors="replace")
                found = re.search(r'\|\s*Dynamic\s*\(W\)\s*\|\s*([0-9.]+)',report,re.I)
                dynamic = found[1] if found else "see power.rpt"
                status = "FULL" if matched == total and total > 0 else "CHECK"
                writer.writerow([n,pct,f"V{m}",640*n*n,skips[m],dynamic,matched,total,status])
                output.flush()
                print(f"{tag} skips={skips[m]} dynamic_W={dynamic} nets={matched}/{total} {status}",flush=True)
                if status != "FULL":
                    raise SystemExit(f"Check SAIF mapping in {dest}/unmatched.rpt and estimate.txt")
    print("Check SAIF matching before interpreting estimates.", work)


if __name__ == "__main__":
    main()
