# ============================================================================
# run_zcu104_micro_synth.tcl
# Out-of-context Vivado micro-synthesis pre-check on ZCU104 (xczu7ev-ffvc1156-2-e)
# Run:  vivado -mode batch -source run_zcu104_micro_synth.tcl
# ============================================================================
set part_name "xczu7ev-ffvc1156-2-e"
set clk_period_ns 4.000   ;# 250 MHz target
set out_dir "./zcu104_micro_reports"
file mkdir $out_dir

# Synthesize each primitive out-of-context and dump utilization + timing
set modules {
    {cyclic_shifter_2d cyclic_shifter_2d.sv}
    {check_node_unit   check_node_unit.sv}
    {error_node_lane   error_node_lane.sv}
}

foreach item $modules {
    set top [lindex $item 0]
    set src [lindex $item 1]
    puts "=== Synthesizing $top on $part_name (target ${clk_period_ns} ns) ==="
    create_project -in_memory -part $part_name
    read_verilog -sv $src
    synth_design -top $top -part $part_name -mode out_of_context -flatten_hierarchy rebuilt
    create_clock -name clk -period $clk_period_ns [get_ports clk]
    report_utilization -file "${out_dir}/${top}_util.rpt"
    report_timing_summary -file "${out_dir}/${top}_timing.rpt"
    close_project
}

puts "=== All ZCU104 micro-synthesis reports saved to $out_dir ==="
