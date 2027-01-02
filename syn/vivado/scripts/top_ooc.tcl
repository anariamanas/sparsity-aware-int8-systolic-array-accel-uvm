# Invoked by run_top_ooc.sh from the repository root.
if {$argc != 2} {error "Expected N and output directory"}
lassign $argv n out
if {$n ni {4 8}} {error "Expected N=4 or N=8"}
set part xc7a100tcsg324-1
set site BUFGCTRL_X0Y0
file mkdir $out
read_verilog [list rtl/processing_element/pe_sparse.v \
    rtl/systolic_array/delay_line.v rtl/systolic_array/systolic_array.v \
    rtl/apb/apb_control.v rtl/axis/array_axis.v rtl/top/accelerator_top.v]
read_xdc syn/vivado/constraints/top.xdc
synth_design -top accelerator_top -part $part -generic N=$n -mode out_of_context
set width [llength [get_ports -quiet -regexp {^m_axis_y_tdata\[[0-9]+\]$}]]
if {$width != 32*$n} {error "Unexpected stream output width $width"}
set clkobj [get_clocks -quiet core]
if {[llength $clkobj]!=1 || abs([get_property PERIOD $clkobj]-10.0)>0.001} {
    error "Missing 10 ns clock"
}
if {[llength [get_sites -quiet $site]]!=1} {error "Missing $site"}
set_property HD.CLK_SRC $site [get_ports PCLK]
write_checkpoint -force $out/synth.dcp
report_utilization -file $out/synth_utilization.rpt
report_timing_summary -delay_type min_max -report_unconstrained -file $out/synth_timing.rpt
puts "TOP_SYNTH N=$n bits=$width"
opt_design
place_design -directive Explore
phys_opt_design
route_design
report_route_status -file $out/route_status.rpt
if {![report_route_status -boolean_check ROUTED_FULLY] ||
    [report_route_status -boolean_check ERRORS_IN_ROUTES]} {
    error "Incomplete routing. Inspect $out/route_status.rpt"
}
write_checkpoint -force $out/routed.dcp
report_drc -file $out/drc.rpt
set errors [llength [get_drc_violations -quiet -filter {SEVERITY == Error}]]
report_utilization -file $out/utilization.rpt
report_timing_summary -delay_type min_max -report_unconstrained -file $out/timing.rpt
report_timing -delay_type max -max_paths 10 -file $out/setup.rpt
report_timing -delay_type min -max_paths 10 -file $out/hold.rpt
report_high_fanout_nets -max_nets 10 -file $out/fanout.rpt
if {$errors} {error "Found $errors DRC errors. Inspect $out/drc.rpt"}
puts "TOP_ROUTED N=$n DRC_errors=0"
