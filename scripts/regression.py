"""Run the release simulation suite in a fresh workspace for each invocation."""
import csv
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SIZES = (4, 8)


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def check_bins(path, count):
    with path.open(newline="") as stream:
        rows = list(csv.DictReader(stream))
    names = {(r.get("group", ""), r["bin"]) for r in rows}
    require(len(rows) == len(names) == count, f"Expected {count} unique bins in {path}")
    for r in rows:
        require(int(r["hits"] if "hits" in r else r["total"]) > 0,
                f"Uncovered bin {r['bin']} in {path.name}")


def main():
    base = ROOT / "results/regression"
    base.mkdir(parents=True, exist_ok=True)
    out = Path(tempfile.mkdtemp(dir=base, prefix="run-"))
    summary = out / "summary.txt"

    def report(line):
        print(line, flush=True)
        with summary.open("a") as f:
            print(line, file=f)

    report(f"Regression reports: {out}")
    stage = "preflight"
    try:
        tools = ["make", "bash", os.environ.get("VERILATOR", "verilator"),
                 "iverilog", "vvp", "xvlog", "xelab", "xsim"]
        missing = [t for t in tools if not shutil.which(t)]
        require(not missing, "Missing tools: " + ", ".join(missing))
        with (out / "revision.txt").open("w") as f:
            for args in (["rev-parse", "HEAD"], ["status", "--short"]):
                subprocess.run(["git", *args], cwd=ROOT, stdout=f, check=True)
        # Never read a previously generated CSV or cached simulator snapshot.
        with tempfile.TemporaryDirectory(dir=out, prefix="work-") as tmp:
            work = Path(tmp)
            for name in ("rtl", "sva", "tb", "scripts"):
                shutil.copytree(ROOT/name, work/name,
                                ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
            for name in ("Makefile", "Makefile.axis", "Makefile.apb", "Makefile.top"):
                shutil.copy2(ROOT/name, work/name)
            env = os.environ.copy()
            for key in ("MAKEFLAGS", "MFLAGS", "MAKELEVEL", "GNUMAKEFLAGS"):
                env.pop(key, None)

            def run(name, cmd, markers=()):
                nonlocal stage
                stage = name
                log = out / (name + ".log")
                print(f"Running {name}", flush=True)
                with log.open("w") as f:
                    result = subprocess.run(cmd, cwd=work, env=env, stdout=f,
                                            stderr=subprocess.STDOUT)
                text = log.read_text(errors="replace")
                require(result.returncode == 0, f"exit {result.returncode}")
                for marker in markers:
                    require(re.search(marker, text, re.M), f"Missing result {marker}")
                return text

            run("python", ["make", "python"], [r"^Ran [1-9]\d* tests?", r"^OK\s*$"])
            report("PASS Python model")
            run("pe", ["make", "pe"], [r"RESULT\s*:\s*PASS"])
            run("exhaustive", ["make", "pe-exhaustive"],
                [rf"PASS V{m}\s+pairs=65536\s+skips={v}\b" for m, v in enumerate((0,256,511))])
            report("PASS PE assertions and exhaustive V0/V1/V2")
            for n in SIZES:
                run(f"core{n}", ["make", "lint", "array", "reset-test", f"N={n}"],
                    [rf"PASS N={n} tiles=888\b", rf"PASS N={n} reset.*=3\b"])
                run(f"coverage{n}", ["make", "coverage", f"N={n}"],
                    [rf"Functional coverage N={n}: 114/114"])
                report(f"PASS core N={n} lint, array, reset and coverage")
            for unit in ("apb", "axis", "top"):
                run(unit, ["make", "-f", f"Makefile.{unit}", f"{unit}-test"],
                    [rf"PASS {unit.upper()} N={n}\b" for n in SIZES])
                report(f"PASS {unit} N=4,8")
            for name, directory in (("pe", "pe_coverage"), ("rtl4", "rtl4"), ("rtl8", "rtl8")):
                cmd = ["make", "pe-coverage"] if name == "pe" else ["make", "rtl-coverage", f"N={name[-1]}"]
                run(name+"-coverage", cmd)
                src = work/"results"/directory
                require((src/"summary.txt").stat().st_size > 0, "Missing code coverage")
                shutil.copytree(src, out/directory)
            report("PASS PE and RTL code coverage reports generated")
            text = run("uvm", ["bash", "scripts/run_uvm_interfaces.sh", "42", "2027"],
                       [r"^PASS UVM .*both sizes"])
            for severity in ("ERROR", "FATAL"):
                values = re.findall(rf"^\s*UVM_{severity}\s*:\s*(\d+)\s*$", text, re.M)
                require(values == ["0"]*16, f"Expected 16 zero UVM_{severity} summaries")
            runs = list((work/"build").glob("uvm_interfaces-*"))
            require(len(runs)==1, "Expected one fresh UVM run")
            report("PASS UVM 16 runs, seeds 42 and 2027")
            stage = "coverage audit"
            for n in SIZES:
                for prefix, count in (("coverage",114), ("apb",64), ("axis",48), ("top",32), ("uvm",78)):
                    src = (runs[0]/str(n)/"coverage.csv" if prefix=="uvm" else
                           work/"results/simulation"/f"{prefix}{n}.csv")
                    check_bins(src, count)
                    shutil.copy2(src, out/f"{prefix}{n}.csv")
                report(f"PASS N={n} bins: core 114/114 APB 64/64 AXIS 48/48 top 32/32 UVM 78/78")
        report("PASS full simulation regression")
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.CalledProcessError) as exc:
        report(f"FAIL {stage}: {exc}")
        log = out/f"{stage}.log"
        if log.is_file():
            print("\n".join(log.read_text(errors="replace").splitlines()[-15:]))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
