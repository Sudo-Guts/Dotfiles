# Candidato sin validar funcionalmente.
source [file join [file dirname [info script]] common.tcl]
guts::start floorplan ""
# Geometría de laboratorio, no optimización de área.
initialize_floorplan -die_area {0 0 200 200} -core_area {10 10 190 190} -site $::env(PLACE_SITE)
dict for {layer xy} $::guts::tracks {
    lassign [dict get $xy X] x0 dx
    lassign [dict get $xy Y] y0 dy
    make_tracks $layer -x_offset $x0 -x_pitch $dx -y_offset $y0 -y_pitch $dy
}
place_pins -hor_layers $::env(IO_PIN_H_LAYER) -ver_layers $::env(IO_PIN_V_LAYER)
tapcell -distance $::env(FP_TAPCELL_DIST) -tapcell_master $::env(FP_WELLTAP_CELL) \
    -endcap_master $::env(FP_ENDCAP_CELL)
guts::power_connections
guts::power_grid
guts::save
