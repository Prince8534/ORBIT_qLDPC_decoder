# Synthesize & route synchronous-BRAM pipelined ORBIT unified core on ZCU104 (250 MHz)
set_param general.maxThreads 8
set part_name "xczu7ev-ffvc1156-2-e"
set out_dir "zcu104_bram_out"
file mkdir $out_dir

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
    rtl/orbit_unified_core_bram.sv \
]
add_files $rtl_files
set_property include_dirs [list rtl] [current_fileset]

if {$code_cfg eq "72"} {
    set_property verilog_define [list USE_ROM_72] [current_fileset]
} elseif {$code_cfg eq "288"} {
    set_property verilog_define [list USE_ROM_288] [current_fileset]
}

synth_design -top orbit_unified_core_bram -part $part_name -mode out_of_context
create_clock -name clk -period 4.000 [get_ports clk]
report_utilization -file "$out_dir/util_synth_${code_cfg}.rpt"

opt_design
place_design
route_design
report_utilization -file "$out_dir/util_route_${code_cfg}.rpt"
report_timing_summary -file "$out_dir/timing_route_${code_cfg}.rpt"
report_power -file "$out_dir/power_route_${code_cfg}.rpt"

# Clean auto-summary (no regex parens bugs)
puts "\n=== SUMMARY: orbit_unified_core_bram BB${code_cfg} ==="
set fh [open "$out_dir/timing_route_${code_cfg}.rpt" r]
set tl [split [read $fh] "\n"]; close $fh
for {set i 0} {$i < [llength $tl]} {incr i} {
    if {[string match "*WNS(ns)*" [lindex $tl $i]]} {
        puts [lindex $tl $i]
        puts [lindex $tl [expr {$i + 2}]]
        break
    }
}
set fh [open "$out_dir/util_route_${code_cfg}.rpt" r]
set ul [split [read $fh] "\n"]; close $fh
foreach ln $ul {
    if {[string match "*CLB LUTs*" $ln] || [string match "*Register as Flip Flop*" $ln] || \
        [string match "*Block Ram Tile*" $ln] || [string match "*RAMB36*" $ln] || \
        [string match "*RAMB18*" $ln] || [string match "*| DSPs*" $ln]} {
        puts $ln
    }
}
set fh [open "$out_dir/power_route_${code_cfg}.rpt" r]
set pl [split [read $fh] "\n"]; close $fh
foreach ln $pl {
    if {[string match "*Total On-Chip Power*" $ln] || [string match "*Dynamic (W)*" $ln] || \
        [string match "*Device Static (W)*" $ln] || [string match "*| Confidence Level*" $ln]} {
        puts $ln
    }
}
puts "=== DONE BB${code_cfg} -> $out_dir/ ==="
