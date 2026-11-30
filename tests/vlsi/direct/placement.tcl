source [file join [file dirname [info script]] common.tcl]
guts::start placement floorplan
guts::setup_rc
global_placement -density 0.40
estimate_parasitics -placement
detailed_placement
check_placement -verbose
global_connect
guts::save
