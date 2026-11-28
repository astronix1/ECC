# -----------------------------------------------------------------------------
# Vivado Batch Synthesis & Implementation Script for ECC Hardware Accelerator
# Usage: vivado -mode batch -source scripts/vivado_synth.tcl
# -----------------------------------------------------------------------------

set part_name "xc7a100tcsg324-1"
set top_module "ecc_top"

file mkdir reports
file mkdir build/vivado

# Read RTL sources
read_verilog rtl/ecc_malu.v
read_verilog rtl/ecc_mod_mult.v
read_verilog rtl/ecc_mod_inv.v
read_verilog rtl/ecc_regfile.v
read_verilog rtl/ecc_pau.v
read_verilog rtl/ecc_top.v

# Read constraints
read_xdc constraints/ecc_top.xdc

# Run Synthesis
synth_design -top $top_module -part $part_name -mode out_of_context
write_checkpoint -force build/vivado/post_synth.dcp

# Generate post-synthesis reports
report_utilization -file reports/vivado_synth_utilization.rpt
report_timing_summary -file reports/vivado_synth_timing.rpt
report_power -file reports/vivado_synth_power.rpt

# Export gate-level Verilog netlist for post-synthesis simulation
write_verilog -force -mode funcsim sim/ecc_top_postsynth.v

# Run Implementation (Opt -> Place -> Route)
opt_design
place_design
route_design
write_checkpoint -force build/vivado/post_route.dcp

# Generate post-route reports
report_utilization -file reports/vivado_route_utilization.rpt
report_timing_summary -file reports/vivado_route_timing.rpt
report_power -file reports/vivado_route_power.rpt

puts "Vivado Synthesis and Implementation Complete. Reports saved in reports/"
