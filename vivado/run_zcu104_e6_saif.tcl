# ============================================================================
# run_zcu104_e6_saif.tcl
# Complete offline Vivado xsim SAIF switching-activity power flow for all
# 3 ZCU104 E6 configurations (E=5, 250 MHz target, xczu7ev-ffvc1156-2-e).
#
# For each config (36 / 72 / 144 lanes):
#   1. Runs behavioral RTL simulation in Vivado xsim to capture real SAIF
#      switching activity across 24 reproducible decode windows.
#   2. Opens cached routed .dcp if present, otherwise runs synth + opt +
#      place + route and caches the routed .dcp.
#   3. Reports BOTH vectorless power AND SAIF-annotated power side-by-side.
#
# Run in Vivado Tcl Shell from C:\Users\SkiffSVG\Desktop\orbit_qldpc_decoder:
#   source vivado/run_zcu104_e6_saif.tcl
# ============================================================================
set_param general.maxThreads 8
set part_name     "xczu7ev-ffvc1156-2-e"
set clk_period_ns 4.000
set out_dir       "./zcu104_saif_reports"
file mkdir $out_dir

set rtl_files [list \
    "rtl/cyclic_shifter_2d.sv" \
    "rtl/check_node_unit_pipe.sv" \
    "rtl/error_node_lane.sv" \
    "rtl/orbit_top_mem_param.sv" \
]

# {label  verilog_define}
set configs {
    {72_12_6_36lane    USE_ROM_72}
    {144_12_12_72lane  ""}
    {288_12_18_144lane USE_ROM_288}
}

foreach cfg $configs {
    set lbl     [lindex $cfg 0]
    set syn_def [lindex $cfg 1]

    set saif_file "${out_dir}/${lbl}.saif"
    set dcp_file  "${out_dir}/${lbl}_routed.dcp"
    set sim_snap  "sim_${lbl}"

    puts "=== STEP 1: Capturing xsim SAIF activity for $lbl ==="
    set ::env(SAIF_OUT) $saif_file

    # 1a. Compile with xvlog
    set xvlog_cmd [list xvlog -sv -i ./rom -log "${out_dir}/${lbl}_xvlog.log"]
    if {$syn_def ne ""} {
        lappend xvlog_cmd -d $syn_def
    }
    foreach rf $rtl_files {
        lappend xvlog_cmd $rf
    }
    lappend xvlog_cmd "tb/tb_orbit_saif.sv"
    puts "Running: $xvlog_cmd"
    if {[catch {exec {*}$xvlog_cmd} out]} {
        puts "XVLOG FAILED for $lbl:"
        puts $out
        return -code error "xvlog failed for $lbl"
    }
    puts $out

    # 1b. Elaborate with xelab (explicit -timescale avoids mixed-timescale error)
    set xelab_cmd [list xelab tb_orbit_saif -timescale 1ns/1ps -snapshot $sim_snap -debug typical -log "${out_dir}/${lbl}_xelab.log"]
    puts "Running: $xelab_cmd"
    if {[catch {exec {*}$xelab_cmd} out]} {
        puts "XELAB FAILED for $lbl:"
        puts $out
        return -code error "xelab failed for $lbl"
    }
    puts $out

    # 1c. Simulate with xsim and dump SAIF
    set xsim_cmd [list xsim $sim_snap -tclbatch vivado/xsim_dump_saif.tcl -log "${out_dir}/${lbl}_xsim.log"]
    puts "Running: $xsim_cmd"
    if {[catch {exec {*}$xsim_cmd} out]} {
        puts "XSIM FAILED for $lbl:"
        puts $out
        return -code error "xsim failed for $lbl"
    }
    puts $out

    if {![file exists $saif_file]} {
        puts "ERROR: SAIF file not created for $lbl"
        continue
    }

    puts "=== STEP 2: Loading or building routed DCP for $lbl ==="
    if {[file exists $dcp_file]} {
        puts "Opening cached routed checkpoint: $dcp_file"
        open_checkpoint $dcp_file
    } else {
        create_project -in_memory -part $part_name
        set_property include_dirs [list ./rom] [current_fileset]
        read_verilog -sv $rtl_files
        if {$syn_def ne ""} {
            synth_design -top orbit_top_mem_param -part $part_name -mode out_of_context \
                -verilog_define $syn_def \
                -generic E=5 \
                -flatten_hierarchy rebuilt
        } else {
            synth_design -top orbit_top_mem_param -part $part_name -mode out_of_context \
                -generic E=5 \
                -flatten_hierarchy rebuilt
        }
        create_clock -name clk -period $clk_period_ns [get_ports clk]
        opt_design
        place_design
        route_design
        write_checkpoint -force $dcp_file
        report_utilization    -file "${out_dir}/${lbl}_routed_util.rpt"
        report_timing_summary -file "${out_dir}/${lbl}_routed_timing.rpt"
    }

    puts "=== STEP 3: Vectorless vs SAIF-annotated report_power for $lbl ==="
    reset_switching_activity -all
    report_power -file "${out_dir}/${lbl}_vectorless_power.rpt"

    read_saif -strip_path tb_orbit_saif/dut $saif_file
    report_power -file "${out_dir}/${lbl}_saif_power.rpt"

    close_design
    puts "=== Completed $lbl ==="
}

puts "=== All E6 SAIF power reports saved to $out_dir ==="
