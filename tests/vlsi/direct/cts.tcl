source [file join [file dirname [info script]] common.tcl]
guts::start cts placement
guts::setup_rc
estimate_parasitics -placement
clock_tree_synthesis -root_buf $::env(CTS_ROOT_BUFFER) -buf_list $::env(CTS_CLK_BUFFERS)
detailed_placement
check_placement -verbose
global_connect
set_propagated_clock [all_clocks]
report_cts
guts::save
