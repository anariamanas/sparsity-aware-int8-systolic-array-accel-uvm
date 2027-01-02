# Internal paths only. No board or external bus delays are assumed.
create_clock -name core -period 10.000 [get_ports PCLK]
