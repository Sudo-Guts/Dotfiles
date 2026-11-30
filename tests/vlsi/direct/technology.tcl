# Candidato experimental: configura OpenROAD desde las vistas C4 de Open PDKs.
# No ejecuta el flujo LibreLane ni utiliza plataformas ORFS.
namespace eval guts {
    variable family
    variable root
    variable variant
    variable library
    variable corner

    proc require_file {path} {
        variable root
        set path [file normalize $path]
        if {[string first "${root}/" $path] != 0 || ![file isfile $path] || [file type $path] ne "file" || [file size $path] <= 0} {
            error "Vista fuera del PDK o ausente: $path"
        }
        return $path
    }

    proc load_technology {} {
        variable family
        variable root
        variable variant
        variable library
        variable corner
        set family $::env(GUTS_DIRECT_TECH)
        set root [file normalize $::env(GUTS_DIRECT_PDK_ROOT)]
        switch -- $family {
            gf180 {
                set variant gf180mcuC
                set library gf180mcu_fd_sc_mcu9t5v0
                set corner tt_025C_5v00
            }
            sky130 {
                set variant sky130A
                set library sky130_fd_sc_hd
                set corner tt_025C_1v80
            }
            default {error "Tecnología no contemplada: $family"}
        }
        set ::env(PDK_ROOT) $root
        set ::env(PDK) $variant
        set ::env(STD_CELL_LIBRARY) $library
        unset -nocomplain ::env(PAD_CELL_LIBRARY)
        set tech [file join $root $variant libs.tech librelane]
        source [require_file [file join $tech config.tcl]]
        source [require_file [file join $tech $library config.tcl]]
        if {$::env(PDK) ne $variant || $::env(STD_CELL_LIBRARY) ne $library} {
            error "La configuración PDK cambió la selección"
        }

        set ::guts::tech_lef [require_file [lindex [dict get $::env(TECH_LEFS) nom_*] 0]]
        if {[llength [dict get $::env(TECH_LEFS) nom_*]] != 1} {
            error "Tech LEF nominal ambiguo"
        }
        set ::guts::liberty [require_file [string trim [dict get $::env(CELL_LIBS) *_$corner]]]
        set ::guts::cell_lefs [lmap p $::env(CELL_LEFS) {require_file $p}]
        set ::guts::cell_gds [lmap p $::env(CELL_GDS) {require_file $p}]
        set ::guts::cdl [require_file $::env(CELL_CDLS)]
        set ::guts::verilog [require_file $::env(CELL_VERILOG_MODELS)]
        set ::guts::rcx [require_file [dict get $::env(RCX_RULESETS) nom_*]]
        foreach key {FP_TRACKS_INFO MAGICRC MAGIC_TECH NETGEN_SETUP KLAYOUT_TECH KLAYOUT_PROPERTIES KLAYOUT_DEF_LAYER_MAP KLAYOUT_DRC_RUNSET} {
            require_file $::env($key)
        }
        if {$family eq "gf180"} {
            require_file $::env(KLAYOUT_LVS_SCRIPT)
        }
        set ::guts::tracks [read_tracks $::env(FP_TRACKS_INFO)]
    }

    proc read_tracks {path} {
        set tracks [dict create]
        set handle [open [require_file $path] r]
        try {
            while {[gets $handle line] >= 0} {
                set row [regexp -all -inline {\S+} $line]
                if {[llength $row] == 0 || [string index [lindex $row 0] 0] eq "#"} {continue}
                if {[llength $row] != 4} {error "Fila tracks.info inválida: $line"}
                lassign $row layer direction offset pitch
                if {$direction ni {X Y} || ![string is double -strict $offset] ||
                    ![string is double -strict $pitch] || $pitch <= 0 ||
                    [dict exists $tracks $layer $direction]} {
                    error "Track inválido o duplicado: $line"
                }
                dict set tracks $layer $direction [list $offset $pitch]
            }
        } finally {close $handle}
        foreach layer [dict keys $tracks] {
            if {![dict exists $tracks $layer X] || ![dict exists $tracks $layer Y]} {
                error "Falta eje de track en $layer"
            }
        }
        if {[dict size $tracks] == 0} {error "Sin tracks"}
        return $tracks
    }

    proc reserve_stage {run stage} {
        if {![regexp {^(floorplan|placement|cts|routing|sta|gds|drc|lvs)$} $stage] ||
            ![file isdirectory $run]} {error "Etapa o RUN inválido"}
        set dst [file join $run $stage]
        if {[file exists $dst] || ![catch {file type $dst}]} {
            error "La etapa ya existe; conservar resultados"
        }
        # Reserva exclusiva, incluso si se ejecutan dos invocaciones de Make.
        # Conservar el marcador al fallar; reintentar en otro RUN.
        set marker [open [file join $run .$stage.reserved] {WRONLY CREAT EXCL}]
        close $marker
        if {[file exists $dst] || ![catch {file type $dst}]} {
            error "Destino concurrente; conservar resultados"
        }
        file mkdir $dst
        return $dst
    }

    proc audit {} {
        foreach name {family variant library corner tech_lef liberty cell_lefs cell_gds cdl verilog rcx tracks} {
            puts "$name=[set ::guts::$name]"
        }
        foreach path $::guts::cell_lefs {puts "lef_file=$path"}
        foreach path $::guts::cell_gds {puts "gds_file=$path"}
        foreach key {PLACE_SITE SCL_POWER_PINS SCL_GROUND_PINS CTS_ROOT_BUFFER CTS_CLK_BUFFERS PDN_VERTICAL_LAYER PDN_HORIZONTAL_LAYER RT_MIN_LAYER RT_MAX_LAYER FP_TRACKS_INFO MAGICRC NETGEN_SETUP KLAYOUT_DRC_RUNSET} {
            puts "$key=$::env($key)"
        }
        foreach key {FP_WELLTAP_CELL FP_ENDCAP_CELL FILL_CELLS SYNTH_TIEHI_CELL SYNTH_TIELO_CELL SYNTH_EXCLUDED_CELL_FILE PNR_EXCLUDED_CELL_FILE} {
            if {[info exists ::env($key)]} {puts "$key=$::env($key)"}
        }
        if {$::guts::family eq "gf180"} {puts "KLAYOUT_LVS_SCRIPT=$::env(KLAYOUT_LVS_SCRIPT)"}
    }
}
