# ============================================================================
# run_zcu104_s6.tcl
# Out-of-context ZCU104 synthesis, place-and-route, timing, util & power
# for orbit_core_s6 (25 SL, even_odd, max_fanout=16, USE_ONCHIP_LFSR=1, s3b register cut).
# Drops 244 host gamma_we cycles/pair (122 cyc/shot) and removes u_gamma_sram!
#
# Device : xczu7ev-ffvc1156-2-e (ZCU104)
# Target : 250 MHz (4.000 ns)
#
# Usage in Vivado Tcl Shell (from repo root C:\Users\SkiffSVG\Desktop\orbit_qldpc_decoder):
#   source vivado/run_zcu104_s6.tcl
# ============================================================================

set_param general.maxThreads 8

set part_name     "xczu7ev-ffvc1156-2-e"
set clk_period_ns 4.000   ;# 250 MHz constraint
set out_dir       "./zcu104_s6_reports"
file mkdir $out_dir

set inc_dirs [list "rtl" "v1_core/rtl" "full_parity_pack" "rom"]
set active_inc {}
foreach d $inc_dirs {
    if {[file isdirectory $d]} { lappend active_inc $d }
}

set sram_sv ""
foreach cand { "rtl/orbit_sram_sdp.sv" "v1_core/rtl/orbit_sram_sdp.sv" } {
    if {[file exists $cand]} { set sram_sv $cand; break }
}
set core_sv ""
foreach cand { "rtl/orbit_core_s6.sv" "v1_core/rtl/orbit_core_s6.sv" } {
    if {[file exists $cand]} { set core_sv $cand; break }
}
if {$sram_sv eq "" || $core_sv eq ""} {
    error "Missing orbit_sram_sdp.sv ($sram_sv) or orbit_core_s6.sv ($core_sv)"
}

puts "=== [1/1] OOC Synth + P&R: orbit_core_s6 (WINDOW_MODE=1, WIN_W=12, WIN_C=8, USE_ONCHIP_LFSR=1) ==="
create_project -in_memory -part $part_name
set_property include_dirs $active_inc [current_fileset]

read_verilog -sv [list $sram_sv $core_sv]

synth_design -top orbit_core_s6 \
             -part $part_name \
             -mode out_of_context \
             -flatten_hierarchy rebuilt \
             -generic WINDOW_MODE=1 \
             -generic WIN_W=12 \
             -generic WIN_C=8 \
             -generic USE_ONCHIP_LFSR=1

create_clock -name clk -period $clk_period_ns [get_ports clk]
report_utilization    -file "${out_dir}/s6_synth_util.rpt"
report_timing_summary -file "${out_dir}/s6_synth_timing.rpt"

opt_design
place_design -directive ExtraTimingOpt
phys_opt_design -directive AggressiveFanoutOpt
phys_opt_design -directive ExploreWithHoldFix
route_design -directive AggressiveExplore
phys_opt_design -directive AggressiveExplore

report_utilization    -file "${out_dir}/s6_routed_util.rpt"
report_timing_summary -file "${out_dir}/s6_routed_timing.rpt"
report_power          -file "${out_dir}/s6_routed_power.rpt"
report_timing -delay_type max -max_paths 5 -sort_by slack -path_type full \
              -file "${out_dir}/s6_top5_paths.rpt"
write_checkpoint -force     "${out_dir}/s6_routed.dcp"

puts ""
puts "============================================================================"
puts "  ZCU104 POST-ROUTE SUMMARY: orbit_core_s6 (25 SL, USE_ONCHIP_LFSR=1, s3b cut, max_fanout=8)"
puts "============================================================================"

set timing_rpt "${out_dir}/s6_routed_timing.rpt"
set util_rpt   "${out_dir}/s6_routed_util.rpt"
set pwr_rpt    "${out_dir}/s6_routed_power.rpt"

set wns "N/A"; set tns "N/A"; set tns_fail "N/A"; set tns_tot "N/A"
set whs "N/A"; set ths "N/A"; set ths_fail "N/A"; set ths_tot "N/A"
set fmax "N/A"
if {[file exists $timing_rpt]} {
    set fp [open $timing_rpt r]
    set lines [split [read $fp] "\n"]
    close $fp
    for {set i 0} {$i < [llength $lines]} {incr i} {
        if {[string match "*WNS(ns)*TNS(ns)*WHS(ns)*" [lindex $lines $i]]} {
            set vals [regexp -all -inline {\S+} [lindex $lines [expr {$i + 2}]]]
            if {[llength $vals] >= 8} {
                set wns      [lindex $vals 0]
                set tns      [lindex $vals 1]
                set tns_fail [lindex $vals 2]
                set tns_tot  [lindex $vals 3]
                set whs      [lindex $vals 4]
                set ths      [lindex $vals 5]
                set ths_fail [lindex $vals 6]
                set ths_tot  [lindex $vals 7]
                catch { set fmax [format "%.2f" [expr {1000.0 / ($clk_period_ns - $wns)}]] }
            }
            break
        }
    }
}
puts [format "  Setup : WNS = %s ns | TNS = %s ns | Fail/Tot = %s / %s | Fmax = %s MHz" $wns $tns $tns_fail $tns_tot $fmax]
puts [format "  Hold  : WHS = %s ns | THS = %s ns | Fail/Tot = %s / %s" $whs $ths $ths_fail $ths_tot]

puts "----------------------------------------------------------------------------"
if {[file exists $util_rpt]} {
    set fp [open $util_rpt r]
    set lines [split [read $fp] "\n"]
    close $fp
    foreach line $lines {
        if {[regexp {^\|\s*(CLB LUTs\*?|CLB Registers|Register as Flip Flop|Block RAM Tile|RAMB36/FIFO\*?|RAMB18|DSPs)\s*\|} $line]} {
            puts "  $line"
        }
    }
}

puts "----------------------------------------------------------------------------"
if {[file exists $pwr_rpt]} {
    set fp [open $pwr_rpt r]
    set lines [split [read $fp] "\n"]
    close $fp
    foreach line $lines {
        if {[regexp {Total On-Chip Power|Dynamic \(W\)|Device Static \(W\)} $line]} {
            puts "  $line"
        }
    }
}

puts "----------------------------------------------------------------------------"
puts "  TOP 5 CRITICAL SETUP PATHS:"
puts "----------------------------------------------------------------------------"
set pidx 1
foreach p [get_timing_paths -delay_type max -max_paths 5 -sort_by slack] {
    set slk  [get_property SLACK $p]
    set sp   [get_property STARTPOINT_PIN $p]
    set ep   [get_property ENDPOINT_PIN $p]
    set ll   [get_property LOGIC_LEVELS $p]
    set dly  [get_property DATAPATH_DELAY $p]
    set ldly [get_property DATAPATH_LOGIC_DELAY $p]
    set ndly [get_property DATAPATH_NET_DELAY $p]
    set lpct "N/A"; set npct "N/A"
    catch {
        set lpct [format "%.1f%%" [expr {100.0 * $ldly / $dly}]]
        set npct [format "%.1f%%" [expr {100.0 * $ndly / $dly}]]
    }
    puts [format "  #%d Slack=%s ns | Levels=%s | Data=%s ns (Logic=%s ns (%s), Route=%s ns (%s))" $pidx $slk $ll $dly $ldly $lpct $ndly $npct]
    puts "     From: $sp"
    puts "     To  : $ep"
    incr pidx
}
puts "============================================================================"
puts "  Reports saved to ${out_dir}/"
puts "============================================================================"

close_project
