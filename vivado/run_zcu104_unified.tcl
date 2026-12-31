# Synthesize & implement unified conflict-free colored ORBIT core on ZCU104 (OOC 250 MHz)
set_param general.maxThreads 8
set part_name "xczu7ev-ffvc1156-2-e"
set out_dir "zcu104_unified_out"
file mkdir $out_dir

# Default: [[72,12,6]] (pass -tclargs 144 or 288 to switch codes)
set code_cfg "72"
if {$argc > 0} { set code_cfg [lindex $argv 0] }

create_project -in_memory -part $part_name
set rtl_files [list \
    rtl/orbit_full_rom_72.svh \
    rtl/orbit_full_rom_144.svh \
    rtl/orbit_full_rom_288.svh \
    rtl/orbit_color_rom_72.svh \
    rtl/orbit_color_rom_144.svh \
    rtl/orbit_color_rom_288.svh \
    rtl/orbit_unified_core.sv \
]
add_files $rtl_files
set_property include_dirs [list rtl] [current_fileset]

if {$code_cfg eq "72"} {
    set_property verilog_define [list USE_ROM_72] [current_fileset]
} elseif {$code_cfg eq "288"} {
    set_property verilog_define [list USE_ROM_288] [current_fileset]
}

synth_design -top orbit_unified_core -part $part_name -mode out_of_context
create_clock -name clk -period 4.000 [get_ports clk]
report_utilization -file "$out_dir/util_synth_${code_cfg}.rpt"
report_timing_summary -file "$out_dir/timing_synth_${code_cfg}.rpt"

opt_design
place_design
route_design
report_utilization -file "$out_dir/util_route_${code_cfg}.rpt"
report_timing_summary -file "$out_dir/timing_route_${code_cfg}.rpt"
report_power -file "$out_dir/power_route_${code_cfg}.rpt"
puts "DONE unified colored BB${code_cfg} -> $out_dir/"
