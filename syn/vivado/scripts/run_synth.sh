#!/usr/bin/env bash
# Run from the repository root. A successful run may still have negative slack.
set -euo pipefail
part=xc7a100tcsg324-1
for n in 4 8; do
    out="results/vivado/$part/${n}x${n}"
    mkdir -p "$out"
    vivado -mode batch -nojournal -log "$out/vivado.log" \
        -source syn/vivado/scripts/synth.tcl -tclargs "$part" "$n"
    grep -Fq "SYNTH_COMPLETE N=$n " "$out/vivado.log" || {
        echo "Incomplete synthesis. Check $out/vivado.log" >&2
        exit 1
    }
    echo "=== ${n}x${n} post-synthesis estimates ==="
    grep -E '^[[:space:]]*\|[[:space:]]*(Slice LUTs|Slice Registers|Block RAM Tile|DSPs|DSP48E1)' "$out/utilization.rpt" || true
    grep -m1 -A2 'WNS(ns)' "$out/timing.rpt" || true
done
