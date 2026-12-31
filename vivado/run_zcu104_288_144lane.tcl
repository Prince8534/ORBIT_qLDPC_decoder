# ============================================================================
# run_zcu104_288_144lane.tcl
# True 144-lane 288_12_18 two-gross ZCU104 synth + P&R + power report
# Uses exact orbit_rom_288_12_18_mid.svh (4-bit shift_b) + 91,584-edge BRAM!
# No FPGA board required.
#
# Run in Vivado Tcl Shell from Desktop\orbit_qldpc_decoder:
#   source vivado/run_zcu104_288_144lane.tcl
# ============================================================================
set_param general.maxThreads 8
set part_name "xczu7ev-ffvc1156-2-e"
set clk_period_ns 4.000
set out_dir "./zcu104_288_reports"
file mkdir $out_dir

puts "=== (E6 144-lane) Synthesizing orbit_top_mem_param for 288_12_18 two-gross (E=5) ==="
create_project -in_memory -part $part_name
set_property include_dirs [list ./rom] [current_fileset]
read_verilog -sv {rtl/cyclic_shifter_2d.sv rtl/check_node_unit_pipe.sv rtl/error_node_lane.sv rtl/orbit_top_mem_param.sv}
synth_design -top orbit_top_mem_param -part $part_name -mode out_of_context \
    -verilog_define USE_ROM_288 \
    -generic E=5 \
    -flatten_hierarchy rebuilt
create_clock -name clk -period $clk_period_ns [get_ports clk]
report_utilization    -file "${out_dir}/288_12_18_144lane_synth_util.rpt"
report_timing_summary -file "${out_dir}/288_12_18_144lane_synth_timing.rpt"

puts "=== Running opt/place/route + report_power for 144-lane 288_12_18 ==="
opt_design
place_design
route_design
report_utilization    -file "${out_dir}/288_12_18_144lane_routed_util.rpt"
report_timing_summary -file "${out_dir}/288_12_18_144lane_routed_timing.rpt"
report_power          -file "${out_dir}/288_12_18_144lane_routed_power.rpt"
close_project

puts "=== True 144-lane two-gross reports saved to $out_dir ==="
