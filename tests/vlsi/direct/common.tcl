# Laboratorio GF180 C. Sólo para un proveedor verificado en una VM.
# Las etapas nunca se activan desde dotfiles install/update ni desde ASIC.
source [file join [file dirname [info script]] technology.tcl]
guts::load_technology
if {$::guts::family ne "gf180"} {error "Flujo físico candidato sólo para GF180 C"}
if {![llength [info commands read_db]]} {error "Se requiere OpenROAD real"}

namespace eval guts {
    variable run [file normalize $::env(GUTS_DIRECT_RUN)]
    variable output
    if {![file isdirectory $run]} {error "RUN debe ser un directorio nuevo de laboratorio"}

    proc input {name} {
        variable run
        set path [file join $run input $name]
        if {![file isfile $path] || [file type $path] ne "file" || [file size $path] <= 0} {
            error "Entrada ausente/no regular: $path"
        }
        return $path
    }

    proc start {stage previous} {
        variable run
        variable output
        set output [file join $run $stage]
        if {[file exists $output] || ![catch {file type $output}]} {
            error "La etapa ya existe; conservar sus resultados y usar otra ejecución"
        }
        set sdc [input counter.sdc]
        if {$previous eq ""} {
            set netlist [input mapped.v]
        } else {
            set prev [file join $run $previous]
            if {![file isfile [file join $prev DONE]] || ![file isfile [file join $prev design.odb]]} {
                error "Falta etapa previa completa: $previous"
            }
        }
        # El mkdir ocurre únicamente al ejecutar OpenROAD, nunca en audit.
        set output [reserve_stage $run $stage]
        read_liberty $::guts::liberty
        if {$previous eq ""} {
            read_lef $::guts::tech_lef
            foreach path $::guts::cell_lefs {read_lef $path}
            read_verilog $netlist
            link_design counter
        } else {
            read_db [file join $prev design.odb]
        }
        read_sdc $sdc
        set_thread_count 2
    }

    proc save {} {
        variable output
        write_db [file join $output design.odb]
        write_def [file join $output design.def]
        write_verilog [file join $output design.v]
        foreach name {design.odb design.def design.v} {
            if {![file isfile [file join $output $name]] || [file size [file join $output $name]] <= 0} {
                error "Salida ausente: $name"
            }
        }
        # DONE marca que se emitieron archivos, NO que se pasó signoff.
        set f [open [file join $output DONE] {WRONLY CREAT EXCL}]
        puts $f "Etapa ejecutada; revisar los reportes."
        close $f
    }

    proc setup_rc {} {
        # Resultados estimados para placement y CTS, no STA final.
        set rc [dict get $::env(LAYERS_RC) *]
        dict for {layer values} $rc {
            set_layer_rc -layer $layer -resistance [dict get $values res] -capacitance [dict get $values cap]
        }
        dict for {via values} [dict get $::env(VIAS_R) nom_*] {
            set_layer_rc -via $via -resistance [dict get $values res]
        }
        set_wire_rc -signal -layers $::env(SIGNAL_WIRE_RC_LAYERS)
        set_wire_rc -clock -layers $::env(CLOCK_WIRE_RC_LAYERS)
    }

    proc power_connections {} {
        foreach pin $::env(SCL_POWER_PINS) {
            add_global_connection -net $::env(VDD_PIN) -pin_pattern "^${pin}\$" -power
        }
        foreach pin $::env(SCL_GROUND_PINS) {
            add_global_connection -net $::env(GND_PIN) -pin_pattern "^${pin}\$" -ground
        }
        global_connect
    }

    proc power_grid {} {
        # Valores del config.tcl de Open PDKs/LibreLane, no de ORFS.
        set rail $::env(PDN_RAIL_LAYER)
        set v $::env(PDN_VERTICAL_LAYER)
        set h $::env(PDN_HORIZONTAL_LAYER)
        set_voltage_domain -name CORE -power $::env(VDD_PIN) -ground $::env(GND_PIN)
        define_pdn_grid -name core_grid -pins [list $v $h]
        add_pdn_stripe -grid core_grid -layer $rail -width $::env(FP_PDN_RAIL_WIDTH) -followpins
        add_pdn_stripe -grid core_grid -layer $v -width $::env(PDN_VWIDTH) \
            -pitch $::env(PDN_VPITCH) -offset $::env(PDN_VOFFSET) -spacing $::env(PDN_VSPACING)
        add_pdn_stripe -grid core_grid -layer $h -width $::env(PDN_HWIDTH) \
            -pitch $::env(PDN_HPITCH) -offset $::env(PDN_HOFFSET) -spacing $::env(PDN_HSPACING)
        add_pdn_connect -grid core_grid -layers [list $rail $v]
        add_pdn_connect -grid core_grid -layers [list $v $h]
        pdngen
    }
}
