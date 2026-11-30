source [file join [file dirname [info script]] common.tcl]
guts::start routing cts
guts::setup_rc
set_propagated_clock [all_clocks]
set_routing_layers -signal "$::env(RT_MIN_LAYER)-$::env(RT_MAX_LAYER)" \
    -clock "$::env(RT_MIN_LAYER)-$::env(RT_MAX_LAYER)"
global_route -guide_file [file join $::guts::output route.guide]
estimate_parasitics -global_routing
detailed_route -output_drc [file join $::guts::output router-drc.rpt]
filler_placement $::env(FILL_CELLS)
global_connect
check_placement -verbose
# Referencia estructural para LVS; verificar correspondencia de pines PG.
write_cdl -include_fillers -masters $::guts::cdl [file join $::guts::output design.cdl]
guts::save
