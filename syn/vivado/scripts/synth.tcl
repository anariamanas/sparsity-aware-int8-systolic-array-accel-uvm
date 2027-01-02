# Run from the repository root. Arguments: part [N]. Default N is 4.
if {$argc < 1 || $argc > 2} {error "Expected -tclargs PART ?4|8?"}
set part [lindex $argv 0]
set n 4
if {$argc == 2} {set n [lindex $argv 1]}
if {$n ni {4 8}} {error "Use N=4 or N=8"}
if {![regexp {^[a-zA-Z0-9_-]+$} $part] || [llength [get_parts -quiet $part]] != 1} {
    error "Unknown or ambiguous FPGA part: $part"
}
set out [file join results vivado $part "${n}x${n}"]
file mkdir $out
puts "Out-of-context synthesis: part=$part N=$n period=10.0ns"
read_verilog [list rtl/processing_element/pe_sparse.v \
                   rtl/systolic_array/delay_line.v rtl/systolic_array/systolic_array.v]
# Supply the clock before synthesis so it can guide optimization.
read_xdc syn/vivado/constraints/core.xdc
synth_design -top systolic_array -part $part -mode out_of_context -generic N=$n

# Detect accidental use of the default size or a missing clock constraint.
set width [llength [get_ports -quiet -regexp {^result\[[0-9]+\]$}]]
if {$width != 32*$n} {error "Expected [expr {32*$n}] result bits, found $width"}
set coreclk [get_clocks -quiet core]
if {[llength $coreclk] != 1 || abs([get_property PERIOD $coreclk]-10.0) > 0.001} {
    error "Missing or incorrect core clock"
}
report_utilization -file $out/utilization.rpt
report_timing_summary -delay_type min_max -report_unconstrained -file $out/timing.rpt
report_timing -delay_type max -max_paths 10 -file $out/critical_paths.rpt
write_checkpoint -force $out/synth.dcp
puts "SYNTH_COMPLETE N=$n result_bits=$width reports=$out"
