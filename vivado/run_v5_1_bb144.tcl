# ORBIT v5.1 (E=3, B=5, W=3 bypass + FF-only E3 ROM prefetch via keep/dont_touch, 250 MHz) BB144 post-route check on ZCU104
set_param general.maxThreads 8
set part_name "xczu7ev-ffvc1156-2-e"
set out_dir "results/v5_1_bb144"
file mkdir $out_dir

set code_cfg "144"
if {$argc > 0} { set code_cfg [lindex $argv 0] }

create_project -in_memory -part $part_name
set rtl_files [list \
    rtl/orbit_full_rom_${code_cfg}.svh \
    rtl/orbit_color_k2_${code_cfg}.svh \
    rtl/orbit_sram_sdp.sv \
    rtl/orbit_core_v5_1.sv \
]
add_files $rtl_files
set_property include_dirs [list rtl] [current_fileset]

synth_design -top orbit_core_v5_1 -part $part_name -mode out_of_context
create_clock -name clk -period 4.000 [get_ports clk]
report_utilization -file "$out_dir/util_synth_${code_cfg}.rpt"

puts "\n--- POST-SYNTH BRAM CHECK (target: RAMB18E2 == 7, RAMB36E2 == 34) ---"
set rd_brams [get_cells -hier -quiet -filter {NAME =~ *rd_*_r_reg* && REF_NAME =~ RAMB*}]
puts "rd_*_r_reg cells mapped to BRAM: [llength $rd_brams]"
set fh [open "$out_dir/util_synth_${code_cfg}.rpt" r]
foreach ln [split [read $fh] "\n"] {
    if {[string match "*RAMB36E2*" $ln] || [string match "*RAMB18E2*" $ln] || [string match "*LUT as Memory*" $ln]} {
        puts $ln
    }
}
close $fh

opt_design
place_design -directive Default
phys_opt_design -directive Explore
write_checkpoint -force "$out_dir/post_place.dcp"
report_utilization -file "$out_dir/util_place_${code_cfg}.rpt"
report_timing_summary -file "$out_dir/timing_place_${code_cfg}.rpt"

set route_failed [catch { route_design -directive Default } route_err]
if {$route_failed} {
    puts "WARNING: route_design failed: $route_err"
    report_route_status -file "$out_dir/route_status_${code_cfg}.rpt"
    set rpt_util "$out_dir/util_place_${code_cfg}.rpt"
    set rpt_time "$out_dir/timing_place_${code_cfg}.rpt"
    set stage_tag "PLACED-ONLY (ROUTE FAILED)"
} else {
    set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
    if {$wns < 0} {
        puts "Post-route WNS = $wns ns; running post-route phys_opt_design..."
        phys_opt_design -directive Explore
    }
    report_utilization -file "$out_dir/util_route_${code_cfg}.rpt"
    report_timing_summary -file "$out_dir/timing_route_${code_cfg}.rpt"
    report_power -file "$out_dir/power_route_${code_cfg}.rpt"
    report_timing -max_paths 3 -nworst 1 -delay_type max -path_type summary -file "$out_dir/top3_paths_${code_cfg}.rpt"
    set rpt_util "$out_dir/util_route_${code_cfg}.rpt"
    set rpt_time "$out_dir/timing_route_${code_cfg}.rpt"
    set stage_tag "POST-ROUTE"
}

puts "\n=== V5.1 SUMMARY ($stage_tag): orbit_core_v5_1 BB${code_cfg} (E=3, B=5, W=3 bypass + FF-pf, 250 MHz) ==="
set fh [open $rpt_time r]
set tl [split [read $fh] "\n"]; close $fh
for {set i 0} {$i < [llength $tl]} {incr i} {
    if {[string match "*WNS(ns)*" [lindex $tl $i]]} {
        puts [lindex $tl $i]
        puts [lindex $tl [expr {$i + 2}]]
        break
    }
}
set fh [open $rpt_util r]
set ul [split [read $fh] "\n"]; close $fh
foreach ln $ul {
    if {[string match "*CLB LUTs*" $ln] || [string match "*LUT as Logic*" $ln] || \
        [string match "*LUT as Memory*" $ln] || [string match "*Register as Flip Flop*" $ln] || \
        [string match "*Block Ram Tile*" $ln] || [string match "*RAMB36*" $ln] || \
        [string match "*RAMB18*" $ln] || [string match "*MUXF*" $ln] || \
        [string match "*| DSPs*" $ln]} {
        puts $ln
    }
}
if {!$route_failed} {
    set fh [open "$out_dir/power_route_${code_cfg}.rpt" r]
    set pl [split [read $fh] "\n"]; close $fh
    foreach ln $pl {
        if {[string match "*Total On-Chip Power*" $ln] || [string match "*Dynamic (W)*" $ln] || \
            [string match "*Device Static (W)*" $ln] || [string match "*| Confidence Level*" $ln]} {
            puts $ln
        }
    }
    puts "--- Top 3 Paths ---"
    set fh [open "$out_dir/top3_paths_${code_cfg}.rpt" r]
    puts [read $fh]; close $fh
}
puts "=== DONE -> $out_dir/ ==="
