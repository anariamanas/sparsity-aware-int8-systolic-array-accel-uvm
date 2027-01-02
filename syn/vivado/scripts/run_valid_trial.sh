#!/usr/bin/env bash
# Run at repository root. Keep the existing synthesis and implementation DCPs.
set -euo pipefail
mkdir -p results
trial=$(mktemp -d results/valid-trial-XXXXXX)
echo "Trial directory: $trial"
cp -r rtl syn "$trial/"
cd "$trial"
part=xc7a100tcsg324-1
base="results/vivado/$part"
mkdir -p "$base/8x8"
vivado -mode batch -nojournal -log "$base/8x8/vivado.log" \
    -source syn/vivado/scripts/synth.tcl -tclargs "$part" 8
[[ -s "$base/8x8/synth.dcp" ]]
bash syn/vivado/scripts/run_impl.sh --explore 8
runs=("$base"/impl-explore-*)
[[ ${#runs[@]} == 1 && -s "${runs[0]}/8x8/summary.txt" ]]
cp "${runs[0]}/8x8/summary.txt" explore-summary.txt
if awk '/WNS\(ns\)/ {getline; getline; exit !($1 < 0)}' explore-summary.txt; then
    bash syn/vivado/scripts/run_impl.sh --routing "${runs[0]}"
    cp "$base"/impl-routing-*/8x8/summary.txt routing-summary.txt
fi
echo "Trial directory: $trial"
for summary in *-summary.txt; do
    echo "=== $summary ==="
    grep -A2 'WNS(ns)' "$summary"
    grep -A4 '^Negative setup paths' "$summary"
done
