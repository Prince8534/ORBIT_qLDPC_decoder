# ============================================================================
# run_zcu104_e6_scaling.tcl
# E6 Hardware Lane Scaling (36 -> 72 -> 144 lanes) + E4 Power Report on ZCU104
# Device: xczu7ev-ffvc1156-2-e, Target: 250 MHz (4.000 ns)
#
# Run in Vivado Tcl Shell from Desktop\orbit_qldpc_decoder:
#   source vivado/run_zcu104_e6_scaling.tcl
# ============================================================================
set_param general.maxThreads 8
set part_name "xczu7ev-ffvc1156-2-e"
set clk_period_ns 4.000
set out_dir "./zcu104_e6_power_reports"
file mkdir $out_dir

# {label, L, M, ROUNDS, E, do_pnr}
set configs {
    {72_12_6_36lane   6  6  6  5  1}
    {144_12_12_72lane 12 6  12 5  1}
    {288_12_18_144lane 12 12 18 5 0}
}

foreach cfg $configs {
    set lbl    [lindex $cfg 0]
    set L      [lindex $cfg 1]
    set M      [lindex $cfg 2]
    set ROUNDS [lindex $cfg 3]
    set E      [lindex $cfg 4]
    set do_pnr [lindex $cfg 5]

    puts "=== (E6 Scaling) Synthesizing $lbl (L=$L M=$M ROUNDS=$ROUNDS E=$E) ==="
    create_project -in_memory -part $part_name
    set_property include_dirs [list ./rom] [current_fileset]
    read_verilog -sv {rtl/cyclic_shifter_2d.sv rtl/check_node_unit_pipe.sv rtl/error_node_lane.sv rtl/orbit_top_mem.sv}
    synth_design -top orbit_top_mem -part $part_name -mode out_of_context \
        -generic L=$L -generic M=$M -generic ROUNDS=$ROUNDS -generic E=$E \
        -flatten_hierarchy rebuilt
    create_clock -name clk -period $clk_period_ns [get_ports clk]
    report_utilization    -file "${out_dir}/${lbl}_synth_util.rpt"
    report_timing_summary -file "${out_dir}/${lbl}_synth_timing.rpt"

    if {$do_pnr == 1} {
        puts "=== Running opt/place/route + report_power for $lbl ==="
        opt_design
        place_design
        route_design
        report_utilization    -file "${out_dir}/${lbl}_routed_util.rpt"
        report_timing_summary -file "${out_dir}/${lbl}_routed_timing.rpt"
        report_power          -file "${out_dir}/${lbl}_routed_power.rpt"
    }
    close_project
}

puts "=== E6 scaling + power reports saved to $out_dir ==="
