# ============================================================================
# run_zcu104_e4_synth.tcl
# Phase 3 / E4 ZCU104 Synthesis & Timing Closure Verification
# Device: xczu7ev-ffvc1156-2-e (ZCU104), Target: 250 MHz (4.000 ns)
#
# Runs:
#   1. check_node_unit_pipe standalone (verifies WNS >= 0 @ 250 MHz)
#   2. orbit_top full core for E=1, E=3, and E=5 (real synth LUT/FF/BRAM/WNS)
#   3. Full place+route on orbit_top E=5 (real post-route WNS & utilization)
#
# Run in Vivado Tcl Shell:
#   source run_zcu104_e4_synth.tcl
# ============================================================================
set part_name "xczu7ev-ffvc1156-2-e"
set clk_period_ns 4.000   ;# 250 MHz target
set out_dir "./zcu104_e4_reports"
file mkdir $out_dir

# 1. Verify pipelined check_node_unit_pipe closes 250 MHz
puts "=== [1/4] Synthesizing check_node_unit_pipe (E=7, Q=5, DEG=35) ==="
create_project -in_memory -part $part_name
read_verilog -sv check_node_unit_pipe.sv
synth_design -top check_node_unit_pipe -part $part_name -mode out_of_context -generic E=7 -flatten_hierarchy rebuilt
create_clock -name clk -period $clk_period_ns [get_ports clk]
report_utilization    -file "${out_dir}/chk_pipe_util.rpt"
report_timing_summary -file "${out_dir}/chk_pipe_timing.rpt"
close_project

# 2. Full top-level orbit_top synthesis sweep: E in {1, 3, 5}
foreach eval {1 3 5} {
    puts "=== Synthesizing orbit_top (E=$eval, 72 lanes, Q=5) ==="
    create_project -in_memory -part $part_name
    read_verilog -sv {cyclic_shifter_2d.sv check_node_unit_pipe.sv error_node_lane.sv orbit_top.sv}
    synth_design -top orbit_top -part $part_name -mode out_of_context -generic E=$eval -flatten_hierarchy rebuilt
    create_clock -name clk -period $clk_period_ns [get_ports clk]
    report_utilization    -file "${out_dir}/orbit_top_E${eval}_synth_util.rpt"
    report_timing_summary -file "${out_dir}/orbit_top_E${eval}_synth_timing.rpt"

    if {$eval == 5} {
        puts "=== Running full opt/place/route for headline E=5 ==="
        opt_design
        place_design
        route_design
        report_utilization    -file "${out_dir}/orbit_top_E5_routed_util.rpt"
        report_timing_summary -file "${out_dir}/orbit_top_E5_routed_timing.rpt"
    }
    close_project
}

puts "=== E4 ZCU104 reports saved to $out_dir ==="
