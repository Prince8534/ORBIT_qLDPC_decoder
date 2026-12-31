# ORBIT v6.3b_m3_oms_fast (v6.3b_250 + oms_leg1 + ST_INIT_PIPE 147->122, Q_MSG=5/Q_ACC=7) BB144 @ 250 MHz
set_param general.maxThreads 8
set part_name "xczu7ev-ffvc1156-2-e"
set out_dir "results/dual_v6_3b_m3_oms_fast_bb144"
file mkdir $out_dir

set code_cfg "144"
if {$argc > 0} { set code_cfg [lindex $argv 0] }

create_project -in_memory -part $part_name
set rtl_files [list \
    rtl/orbit_full_rom_${code_cfg}.svh \
    rtl/orbit_color_k2_${code_cfg}.svh \
    rtl/orbit_sram_sdp.sv \
    rtl/orbit_core_v6_3b_m3_oms_fast.sv \
    rtl/orbit_dual_v6_3b_m3_oms_fast.sv \
]
add_files $rtl_files
set_property include_dirs [list rtl] [current_fileset]

synth_design -top orbit_dual_v6_3b_m3_oms_fast -part $part_name -mode out_of_context -generic Q_ACC=7
create_clock -name clk -period 4.000 [get_ports clk]
report_utilization -file "$out_dir/util_synth_${code_cfg}.rpt"

opt_design
place_design -directive Explore
phys_opt_design -directive AggressiveExplore
write_checkpoint -force "$out_dir/post_place.dcp"
report_utilization -file "$out_dir/util_place_${code_cfg}.rpt"
report_timing_summary -file "$out_dir/timing_place_${code_cfg}.rpt"

set route_failed [catch { route_design -directive Explore } route_err]
if {$route_failed} {
    puts "WARNING: route_design failed: $route_err"
    report_route_status -file "$out_dir/route_status_${code_cfg}.rpt"
    set rpt_util "$out_dir/util_place_${code_cfg}.rpt"
    set rpt_time "$out_dir/timing_place_${code_cfg}.rpt"
    set stage_tag "PLACED-ONLY (ROUTE FAILED)"
} else {
    foreach dir {AggressiveExplore AggressiveFanoutOpt} {
        set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
        if {$wns >= 0} {
            puts "Timing CLOSED at 250 MHz (WNS = $wns ns)!"
            break
        }
        puts "Post-route WNS = $wns ns; running post-route phys_opt_design -directive $dir ..."
        phys_opt_design -directive $dir
    }
    report_utilization -file "$out_dir/util_route_${code_cfg}.rpt"
    report_timing_summary -file "$out_dir/timing_route_${code_cfg}.rpt"
    report_power -file "$out_dir/power_route_${code_cfg}.rpt"
    report_timing -max_paths 3 -nworst 1 -delay_type max -path_type summary -file "$out_dir/top3_paths_${code_cfg}.rpt"
    set rpt_util "$out_dir/util_route_${code_cfg}.rpt"
    set rpt_time "$out_dir/timing_route_${code_cfg}.rpt"
    set stage_tag "POST-ROUTE"
}

puts "\n=== DUAL_V6_3B_M3_OMS_FAST TRUE SINGLE-PASS 250 MHz SUMMARY ($stage_tag): orbit_core_v6_3b_m3_oms_fast BB${code_cfg} (C=2, W=3, Q_ACC=7, v6.3b_250 (v6.3_cc2v + reg u_c2v_meta wr + max_fanout=16) + reg init + 18 BS, 250 MHz) ==="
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
