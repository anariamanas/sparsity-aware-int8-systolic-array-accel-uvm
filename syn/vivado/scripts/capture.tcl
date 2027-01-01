# Exclude global reset. Include start, preload, processing and drain.
run 200 ns
open_saif activity.saif
set nets [get_objects -r /power_tb/dut/*]
if {[llength $nets] == 0} {error "DUT scope empty"}
log_saif $nets
run all
close_saif
quit
