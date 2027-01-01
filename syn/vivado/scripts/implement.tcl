# Out-of-context implementation. The input DCP already contains the core clock.
if {$argc != 2} {error "Expected size and output directory"}
lassign $argv n out
if {$n ni {4 8}} {error "Expected 4 or 8"}
set part xc7a100tcsg324-1
set dcp [file join results vivado $part "${n}x${n}" synth.dcp]
open_checkpoint $dcp
if {[get_property PART [current_design]] ne $part} {error "Unexpected checkpoint part"}
set width [llength [get_ports -quiet -regexp {^result\[[0-9]+\]$}]]
if {$width != 32*$n} {error "Checkpoint size mismatch: result width $width"}
set core [get_clocks -quiet core]
if {[llength $core] != 1 || abs([get_property PERIOD $core]-10.0)>0.001} {
    error "Expected the 10 ns core clock in the synthesis checkpoint"
}
# Model a common external global buffer for comparison. Revisit at integration.
set site BUFGCTRL_X0Y0
if {[llength [get_sites -quiet $site]] != 1} {error "Missing clock site $site"}
set_property HD.CLK_SRC $site [get_ports clk]
puts "N=$n part=$part OOC clock source=[get_property HD.CLK_SRC [get_ports clk]]"
report_high_fanout_nets -max_nets 10 -file $out/fanout_synth.rpt
opt_design
place_design
phys_opt_design
route_design
report_route_status -file $out/route_status.rpt
report_drc -file $out/drc.rpt
if {![report_route_status -boolean_check ROUTED_FULLY] ||
    [report_route_status -boolean_check ERRORS_IN_ROUTES]} {
    error "Check $out/route_status.rpt for routing problems"
}
write_checkpoint -force $out/routed.dcp
report_utilization -file $out/utilization.rpt
report_timing_summary -delay_type min_max -report_unconstrained -file $out/timing.rpt
report_timing -delay_type max -max_paths 10 -file $out/setup.rpt
report_timing -delay_type min -max_paths 10 -file $out/hold.rpt
report_high_fanout_nets -max_nets 10 -file $out/fanout_routed.rpt
report_design_analysis -congestion -file $out/congestion.rpt
set errors [llength [get_drc_violations -quiet -filter {SEVERITY == Error}]]
puts "ROUTE_COMPLETE N=$n DRC_errors=$errors"
if {$errors} {error "Inspect $out/drc.rpt"}
