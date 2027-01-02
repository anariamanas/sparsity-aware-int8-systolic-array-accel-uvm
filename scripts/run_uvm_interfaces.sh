#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
mkdir -p build
run=$(mktemp -d "$root/build/uvm_interfaces-XXXXXX")
echo "Logs: $run"
for n in 4 8; do
    mkdir "$run/$n"
    cd "$run/$n"
    xvlog "$root"/rtl/{processing_element/pe_sparse,systolic_array/delay_line,systolic_array/systolic_array,axis/array_axis,apb/apb_control,top/accelerator_top}.v
    xvlog -sv -L uvm -d "ACCEL_N=$n" -i "$root/tb/tests" \
        "$root/tb/interfaces/apb_if.sv" "$root/tb/interfaces/axis_if.sv" \
        "$root/tb/uvm/accelerator_pkg.sv" "$root/tb/uvm/uvm_top.sv"
    xelab -L uvm work.uvm_top_tb -s link_sim
    xsim link_sim -runall 2>&1 | tee run.log
    grep -Fq "INTERFACE PASS N=$n " run.log
    for severity in ERROR FATAL; do
        grep -Eq "UVM_${severity}[[:space:]]*:[[:space:]]*0[[:space:]]*$" run.log
    done
done
echo "PASS UVM interfaces both sizes"
