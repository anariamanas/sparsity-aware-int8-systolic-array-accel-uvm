# Fresh Vivado process per case to prevent carrying activity between modes.
lassign $argv dcp n action
open_checkpoint $dcp
if {[get_property PART [current_design]] ne "xc7a100tcsg324-1"} {error "Wrong FPGA"}
if {[llength [get_ports -quiet -regexp {^result\[[0-9]+\]$}]] != 32*$n} {error "Wrong array width"}
if {![report_route_status -boolean_check ROUTED_FULLY] ||
    [report_route_status -boolean_check ERRORS_IN_ROUTES]} {error "Bad routing"}
set core [get_clocks -quiet core]
if {[llength $core]!=1 || abs([get_property PERIOD $core]-10.0)>0.001} {error "Wrong clock"}
if {$action eq "export"} {
    write_verilog -mode funcsim -rename_top power_dut -force design.v
} elseif {$action eq "estimate"} {
    read_saif -strip_path power_tb/dut -out_file unmatched.rpt activity.saif
    report_power -file power.rpt
} else {
    error "Unknown power action"
}
