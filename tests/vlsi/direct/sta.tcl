source [file join [file dirname [info script]] common.tcl]
guts::start sta routing
set_propagated_clock [all_clocks]
define_process_corner -ext_model_index 0 nominal
extract_parasitics -ext_model_file $::guts::rcx
set spef [file join $::guts::output design.spef]
write_spef $spef
if {![file isfile $spef] || [file size $spef] <= 0} {error "SPEF ausente"}
read_spef $spef
# No se estima ni se reemplaza STA por un reporte vacío.
report_checks -path_delay max > [file join $::guts::output setup.rpt]
report_checks -path_delay min > [file join $::guts::output hold.rpt]
report_checks -unconstrained > [file join $::guts::output unconstrained.rpt]
report_worst_slack > [file join $::guts::output slack.rpt]
report_worst_slack -min >> [file join $::guts::output slack.rpt]
report_tns >> [file join $::guts::output slack.rpt]
report_tns -min >> [file join $::guts::output slack.rpt]
guts::save
