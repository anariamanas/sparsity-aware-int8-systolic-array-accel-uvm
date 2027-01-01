# Internal 100 MHz target. External I/O timing depends on the future wrapper.
create_clock -name core -period 10.000 [get_ports clk]
