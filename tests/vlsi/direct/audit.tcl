# Inspección de los archivos reales sin cargar OpenROAD.
source [file join [file dirname [info script]] technology.tcl]
guts::load_technology
guts::audit
