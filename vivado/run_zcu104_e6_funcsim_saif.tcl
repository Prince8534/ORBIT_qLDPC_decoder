# ============================================================================
# run_zcu104_e6_funcsim_saif.tcl
# High-confidence (>95% net match) post-route functional-simulation SAIF
# power flow for all 3 ZCU104 E6 configurations (E=5, 250 MHz target).
#
# Uses orbit_top_mem_wrap (pure packed ports) so write_verilog -mode funcsim
# exports a clean netlist matching tb_orbit_saif_funcsim 1-to-1 with glbl.v.
#
# Run in Vivado Tcl Shell from C:\Users\SkiffSVG\Desktop\orbit_qldpc_decoder:
#   source vivado/run_zcu104_e6_funcsim_saif.tcl
# ============================================================================
set_param general.maxThreads 8
set part_name     "xczu7ev-ffvc1156-2-e"
set clk_period_ns 4.000
set out_dir       "./zcu104_funcsim_saif"
file mkdir $out_dir

set glbl_v [file join $::env(XILINX_VIVADO) data verilog src glbl.v]
if {![file exists $glbl_v]} {
    return -code error "Could not find Xilinx glbl.v at $glbl_v"
}

set rtl_files [list \
    "rtl/cyclic_shifter_2d.sv" \
    "rtl/check_node_unit_pipe.sv" \
    "rtl/error_node_lane.sv" \
    "rtl/orbit_top_mem_param.sv" \
    "rtl/orbit_top_mem_wrap.sv" \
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

    set dcp_file     "${out_dir}/${lbl}_wrap_routed.dcp"
    set funcsim_v    "${out_dir}/${lbl}_wrap_funcsim.v"
    set saif_file    "${out_dir}/${lbl}_funcsim.saif"
    set sim_snap     "sim_fs_${lbl}"

    puts "=== STEP 1: Building or opening routed DCP for $lbl ==="
    if {[file exists $dcp_file]} {
        open_checkpoint $dcp_file
    } else {
        create_project -in_memory -part $part_name
        set_property include_dirs [list ./rom] [current_fileset]
        read_verilog -sv $rtl_files
        if {$syn_def ne ""} {
            synth_design -top orbit_top_mem_wrap -part $part_name -mode out_of_context \
                -verilog_define $syn_def \
                -generic E=5 \
                -flatten_hierarchy rebuilt
        } else {
            synth_design -top orbit_top_mem_wrap -part $part_name -mode out_of_context \
                -generic E=5 \
                -flatten_hierarchy rebuilt
        }
        create_clock -name clk -period $clk_period_ns [get_ports clk]
        opt_design
        place_design
        route_design
        write_checkpoint -force $dcp_file
        report_utilization    -file "${out_dir}/${lbl}_wrap_routed_util.rpt"
        report_timing_summary -file "${out_dir}/${lbl}_wrap_routed_timing.rpt"
    }

    puts "=== STEP 2: Exporting post-route funcsim netlist for $lbl ==="
    write_verilog -force -mode funcsim $funcsim_v

    puts "=== STEP 3: Running xsim post-route funcsim SAIF capture for $lbl ==="
    set ::env(SAIF_OUT) $saif_file

    set xvlog_cmd [list xvlog -log "${out_dir}/${lbl}_xvlog_fs.log" $funcsim_v $glbl_v]
    if {[catch {exec {*}$xvlog_cmd} out]} {
        puts "XVLOG netlist FAILED for $lbl:"
        puts $out
        close_design
        return -code error "xvlog netlist failed for $lbl"
    }

    set xvlog_tb_cmd [list xvlog -sv -log "${out_dir}/${lbl}_xvlog_tb.log"]
    if {$syn_def ne ""} {
        lappend xvlog_tb_cmd -d $syn_def
    }
    lappend xvlog_tb_cmd "tb/tb_orbit_saif_funcsim.sv"
    if {[catch {exec {*}$xvlog_tb_cmd} out]} {
        puts "XVLOG testbench FAILED for $lbl:"
        puts $out
        close_design
        return -code error "xvlog testbench failed for $lbl"
    }

    set xelab_cmd [list xelab tb_orbit_saif_funcsim glbl \
        -L unisims_ver -timescale 1ns/1ps \
        -snapshot $sim_snap -debug typical \
        -log "${out_dir}/${lbl}_xelab_fs.log"]
    if {[catch {exec {*}$xelab_cmd} out]} {
        puts "XELAB FAILED for $lbl:"
        puts $out
        close_design
        return -code error "xelab failed for $lbl"
    }

    set xsim_cmd [list xsim $sim_snap \
        -tclbatch vivado/xsim_dump_saif_funcsim.tcl \
        -log "${out_dir}/${lbl}_xsim_fs.log"]
    if {[catch {exec {*}$xsim_cmd} out]} {
        puts "XSIM FAILED for $lbl:"
        puts $out
        close_design
        return -code error "xsim failed for $lbl"
    }
    puts $out

    puts "=== STEP 4: Vectorless vs High-confidence SAIF report_power for $lbl ==="
    reset_switching_activity -all
    report_power -file "${out_dir}/${lbl}_vectorless_power.rpt"

    read_saif -strip_path tb_orbit_saif_funcsim/dut $saif_file
    report_power -file "${out_dir}/${lbl}_funcsim_saif_power.rpt"

    close_design
    puts "=== Completed High-confidence funcsim SAIF for $lbl ==="
}

puts "=== All High-confidence funcsim SAIF reports saved to $out_dir ==="
