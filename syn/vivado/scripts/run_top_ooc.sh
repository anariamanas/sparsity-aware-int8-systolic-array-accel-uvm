#!/usr/bin/env bash
# Run from the repository root. Optional argument selects a single size.
set -euo pipefail
if (( $# == 0 )); then set -- 4 8
elif (( $# != 1 )) || [[ $1 != 4 && $1 != 8 ]]; then
    echo "Usage: bash $0 [4|8]" >&2
    exit 2
fi
command -v vivado >/dev/null || { echo "Source Vivado settings64.sh first" >&2; exit 1; }
base=results/vivado/xc7a100tcsg324-1
mkdir -p "$base"
run=$(mktemp -d "$base/top-explore-XXXXXX")
echo "Reports: $run"
for n in "$@"; do
    out="$run/${n}x${n}"
    mkdir -p "$out"
    echo "Running accelerator_top N=$n"
    vivado -mode batch -nojournal -log "$out/vivado.log" \
        -source syn/vivado/scripts/top_ooc.tcl -tclargs "$n" "$out" \
        >"$out/console.log" 2>&1 || {
            tail -25 "$out/console.log" >&2
            echo "Failed. See $out/console.log" >&2
            exit 1
        }
    grep -Fq "TOP_ROUTED N=$n DRC_errors=0" "$out/vivado.log" || {
        echo "Incomplete run. Inspect $out/vivado.log" >&2
        exit 1
    }
    for f in synth.dcp routed.dcp timing.rpt setup.rpt hold.rpt utilization.rpt drc.rpt route_status.rpt; do
        [[ -s "$out/$f" ]] || { echo "Missing $out/$f" >&2; exit 1; }
    done
    {
        echo "N=$n routed OOC 100 MHz, internal paths only"
        awk '/WNS\(ns\)/ {getline; getline
            if (NF<12 || $1 !~ /^-?[0-9]+[.][0-9]+$/ || $5 !~ /^-?[0-9]+[.][0-9]+$/ || $9 !~ /^-?[0-9]+[.][0-9]+$/) exit 1
            printf "WNS=%s ns TNS=%s ns setup_fails=%s WHS=%s ns hold_fails=%s WPWS=%s ns\n",$1,$2,$3,$5,$7,$9
            print "Slack check:", ($1<0 || $5<0 || $9<0 || $3 || $7 || $11 ? "VIOLATED" : "MET")
            found=1; exit
        } END {if(!found) {print "Inspect timing.rpt manually"; exit 1}}' "$out/timing.rpt"
        awk -F'|' '$2 ~ /^ *(Slice LUTs|Slice Registers|Block RAM Tile|DSPs) *$/ && !seen[$2]++ {print $2,$3}' "$out/utilization.rpt"
        grep -E 'checking (no_clock|unconstrained_internal_endpoints|no_input_delay|no_output_delay)' "$out/timing.rpt" | sort -u || true
        grep -m1 -A8 'Slack (' "$out/setup.rpt" || true
        grep -E '^(CRITICAL WARNING:|WARNING: .*HD.CLK_SRC)' "$out/vivado.log" || true
    } | tee "$out/summary.txt"
done
