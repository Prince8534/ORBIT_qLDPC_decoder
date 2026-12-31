# ============================================================================
# xsim_dump_saif.tcl
# Batch Tcl script invoked by xsim to record switching activity into SAIF.
# Expects SAIF_OUT environment variable (set by run_zcu104_e6_saif.tcl).
# ============================================================================
set saif_file "orbit_activity.saif"
if {[info exists ::env(SAIF_OUT)]} {
    set saif_file $::env(SAIF_OUT)
}

open_saif $saif_file
log_saif [get_objects -r /tb_orbit_saif/dut/*]
run -all
close_saif
exit
