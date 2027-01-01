#!/usr/bin/env bash
# Run from the repository root. Optional argument selects just one size.
set -euo pipefail
if (( $# == 0 )); then set -- 4 8; fi
base=results/vivado/xc7a100tcsg324-1
for n in "$@"; do
    case "$n" in 4|8) ;; *) echo "Use 4 or 8" >&2; exit 2;; esac
    dcp="$base/${n}x${n}/synth.dcp"
    [[ -s "$dcp" ]] || { echo "Missing $dcp. Run synthesis first." >&2; exit 1; }
done
run=$(mktemp -d "$base/impl-XXXXXX")
echo "Implementation reports: $run"
for n in "$@"; do
    out="$run/${n}x${n}"
    mkdir -p "$out"
    vivado -mode batch -nojournal -log "$out/vivado.log" \
        -source syn/vivado/scripts/implement.tcl -tclargs "$n" "$out"
    grep -Fq "ROUTE_COMPLETE N=$n DRC_errors=0" "$out/vivado.log"
    for report in routed.dcp timing.rpt setup.rpt hold.rpt utilization.rpt drc.rpt route_status.rpt fanout_synth.rpt fanout_routed.rpt; do
        [[ -s "$out/$report" ]] || { echo "Missing $out/$report" >&2; exit 1; }
    done
    {
        echo "=== ${n}x${n} routed OOC, 10 ns. Check slack separately. ==="
        grep -m1 -A2 'WNS(ns)' "$out/timing.rpt"
        grep -E '^[[:space:]]*\|[[:space:]]*(Slice LUTs|Slice Registers|Block RAM Tile|DSPs)' "$out/utilization.rpt" || true
        for stage in synth routed; do
            echo "Fanout $stage"
            grep -E '^\|.*\|[[:space:]]*[0-9]+[[:space:]]*\|' "$out/fanout_$stage.rpt" || true
        done
        grep -m1 -A8 'Slack (' "$out/setup.rpt" || true
        grep -E 'checking (no_clock|unconstrained_internal_endpoints|no_input_delay|no_output_delay)' "$out/timing.rpt" | sort -u || true
        grep -E '^(CRITICAL WARNING:|WARNING: .*HD.CLK_SRC)' "$out/vivado.log" || true
    } > "$out/summary.txt"
done
echo "Implementation reports: $run"
cat "$run"/*/summary.txt
