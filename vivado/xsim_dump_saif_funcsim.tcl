# ============================================================================
# xsim_dump_saif_funcsim.tcl
# Batch Tcl script invoked by xsim to record full post-route funcsim
# switching activity into SAIF. Expects SAIF_OUT environment variable.
# ============================================================================
set saif_file "orbit_funcsim_activity.saif"
if {[info exists ::env(SAIF_OUT)]} {
    set saif_file $::env(SAIF_OUT)
}

open_saif $saif_file
log_saif [get_objects -r /tb_orbit_saif_funcsim/dut/*]
run -all
close_saif
exit
