# ============================================================================
# run_zcu104_e4_full_sweep.tcl
# Full ZCU104 E4 Sweep: E in {1, 3, 5, 7, 12, 35} with real BRAM message banks
# and exact orbit_rom_144_12_12_mid.svh shift tables!
#
# Raises maxThreads to 8 (Windows Vivado ceiling) automatically.
# Runs full opt + place + route on headline E=5 and E=12.
#
# Run in Vivado Tcl Shell:
#   source run_zcu104_e4_full_sweep.tcl
# ============================================================================
set_param general.maxThreads 8
set part_name "xczu7ev-ffvc1156-2-e"
set clk_period_ns 4.000   ;# 250 MHz target
set out_dir "./zcu104_e4_full_reports"
file mkdir $out_dir

foreach eval {1 3 5 7 12 35} {
    puts "=== Synthesizing orbit_top_mem (E=$eval, BRAM + exact ROM, 72 lanes) ==="
    create_project -in_memory -part $part_name
    read_verilog -sv {cyclic_shifter_2d.sv check_node_unit_pipe.sv error_node_lane.sv orbit_top_mem.sv}
    synth_design -top orbit_top_mem -part $part_name -mode out_of_context -generic E=$eval -flatten_hierarchy rebuilt
    create_clock -name clk -period $clk_period_ns [get_ports clk]
    report_utilization    -file "${out_dir}/orbit_mem_E${eval}_synth_util.rpt"
    report_timing_summary -file "${out_dir}/orbit_mem_E${eval}_synth_timing.rpt"

    if {$eval == 5 || $eval == 12} {
        puts "=== Running full opt/place/route for E=$eval ==="
        opt_design
        place_design
        route_design
        report_utilization    -file "${out_dir}/orbit_mem_E${eval}_routed_util.rpt"
        report_timing_summary -file "${out_dir}/orbit_mem_E${eval}_routed_timing.rpt"
    }
    close_project
}

puts "=== Full E={1,3,5,7,12,35} BRAM+ROM reports saved to $out_dir ==="
