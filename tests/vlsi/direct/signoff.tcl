# Reutiliza el stream-out de LibreLane y los decks de Open PDKs, sin flow controller.
source [file join [file dirname [info script]] technology.tcl]
guts::load_technology
if {$::guts::family ne "gf180"} {error "Sólo GF180 C"}
set run [file normalize $::env(GUTS_DIRECT_RUN)]
set stage [lindex $argv 0]
if {$stage ni {gds drc lvs}} {error "Etapa desconocida"}
set out [file join $run $stage]
if {[file exists $out] || ![catch {file type $out}]} {error "Etapa ya existe"}
set routed [file join $run routing]
if {![file isfile [file join $routed DONE]]} {error "Falta routing"}
set def [file join $routed design.def]
set layout [file join $run gds design.gds]
if {![file isfile $def] || [file size $def] <= 0} {error "DEF ausente"}
if {$stage ne "gds" && (![file isfile $layout] || ![file isfile [file join $run gds CHECKED]])} {
    error "Falta GDS de la ejecución comprobado"
}
set out [guts::reserve_stage $run $stage]
switch -- $stage {
    gds {
        set args [list $::env(PYTHON_EXE) $::env(STREAM_SCRIPT) -o $layout -t counter \
            -T $::env(KLAYOUT_TECH) -P $::env(KLAYOUT_PROPERTIES) -M $::env(KLAYOUT_DEF_LAYER_MAP) \
            -l $::guts::tech_lef]
        foreach path $::guts::cell_lefs {lappend args -l $path}
        foreach path $::guts::cell_gds {lappend args -w $path}
        lappend args $def
    }
    drc {
        set args [list $::env(KLAYOUT_EXE) -b -r $::env(KLAYOUT_DRC_RUNSET) \
            -rd "input=$layout" -rd "report=[file join $out design.lyrdb]" \
            -rd variant=C -rd topcell=counter -rd workers=1 -rd threads=2 -rd decks=all]
    }
    lvs {
        # write_cdl entrega la referencia del diseño; añadir el maestro CDL exacto.
        # No sustituir por el CDL de otra plataforma ni ignorar pines.
        set reference [file join $out reference.cdl]
        set dst [open $reference {WRONLY CREAT EXCL}]
        try {
            foreach path [list [file join $routed design.cdl] $::guts::cdl] {
                set src [open $path r]
                try {fcopy $src $dst} finally {close $src}
                puts $dst ""
            }
        } finally {close $dst}
        set args [list $::env(KLAYOUT_EXE) -b -r $::env(KLAYOUT_LVS_SCRIPT) \
            -rd "input=$layout" -rd "schematic=$reference" -rd topcell=counter \
            -rd "report=[file join $out design.lvsdb]" \
            -rd "target_netlist=[file join $out extracted.cir]" \
            -rd run_mode=deep -rd metal_level=5LM -rd metal_top=9K \
            -rd mim_option=B -rd poly_res=1k -rd mim_cap=2 -rd thr=2]
    }
}
set rc [catch {exec {*}$args 2>@1} result]
set log [open [file join $out tool.log] {WRONLY CREAT EXCL}]
puts $log $result
close $log
puts $result
if {$rc} {error "Falló la herramienta; conservar tool.log"}
# El control de los reportes se ejecuta aparte; rc=0 no significa signoff.
