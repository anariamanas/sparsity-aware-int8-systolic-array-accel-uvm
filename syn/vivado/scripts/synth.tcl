# Vivado batch synthesis only. Supply a part number installed on your machine.
if {$argc != 1} {error "Pass an FPGA part with -tclargs"}
file mkdir build
read_verilog [glob rtl/processing_element/*.v rtl/systolic_array/*.v]
synth_design -top systolic_array -part [lindex $argv 0] -mode out_of_context
create_clock -name core -period 10.0 [get_ports clk]
report_utilization -file build/utilization.rpt
report_timing_summary -file build/timing.rpt
