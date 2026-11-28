# Timing constraints for ECC Top (50 MHz = 20.0 ns clock period)
create_clock -period 20.000 -name sys_clk -waveform {0.000 10.000} [get_ports clk]

# False path on async reset
set_false_path -from [get_ports rst_n]
