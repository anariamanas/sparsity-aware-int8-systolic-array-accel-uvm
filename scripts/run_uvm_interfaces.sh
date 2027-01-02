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
    xvlog -sv -i "$root/tb/ral" -i "$root/tb/env" -i "$root/tb/scoreboard" -i "$root/tb/agents/axis_agent" -i "$root/tb/agents/apb_agent" -i "$root/tb/sequences" -L uvm -d "ACCEL_N=$n" -i "$root/tb/tests" \
        "$root/tb/interfaces/apb_if.sv" "$root/tb/interfaces/axis_if.sv" \
        "$root/tb/uvm/accelerator_pkg.sv" "$root/tb/uvm/uvm_top.sv"
    xelab -L uvm work.uvm_top_tb -s link_sim
    check_run() {
        local label=$1 log=$2
        shift 2
        xsim link_sim "$@" -runall 2>&1 | tee "$log"
        grep -Fq "$label PASS N=$n " "$log"
        for severity in ERROR FATAL; do
            grep -Eq "UVM_${severity}[[:space:]]*:[[:space:]]*0[[:space:]]*$" "$log"
        done
    }
    check_run INTERFACE interface.log
    check_run "APB AGENT" agent.log -testplusarg APB_AGENT_TEST
    check_run "AXIS AGENT" axis.log -testplusarg AXIS_AGENT_TEST
    check_run SCOREBOARD scoreboard.log -testplusarg SCOREBOARD_TEST
    check_run RAL ral.log -testplusarg RAL_TEST
done
echo "PASS UVM interfaces, APB, AXIS, scoreboard and RAL both sizes"
