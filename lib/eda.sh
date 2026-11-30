#!/usr/bin/env bash
# EDA: no exportar PATH ni bibliotecas al shell del usuario. Solo el hijo
# usa los wrappers y el loader incluidos en el mismo artefacto C4.
dotfiles_eda_environment() {
    local path="$1"
    shift
    env -u LD_LIBRARY_PATH -u LD_PRELOAD -u PYTHONPATH -u PYTHONHOME \
        -u GHDL_PREFIX -u VERILATOR_ROOT -u TCL_LIBRARY -u TK_LIBRARY \
        -u PDK -u PDK_ROOT -u BASH_ENV -u ENV -u PERL5LIB -u PERL5OPT \
        PYTHONDONTWRITEBYTECODE=1 PATH="$path" "$@"
}

dotfiles_eda_exec() {
    local payload="$1" tool="$2"
    shift 2
    [[ -x "$payload/bin/$tool" && -f "$payload/bin/$tool" ]] || return 1
    dotfiles_eda_environment "$payload/bin:/usr/bin:/bin" "$payload/bin/$tool" "$@"
}

dotfiles_eda_oss_check() {
    local payload="$1" version="$2" observed tool
    python3 - "$payload/share/manifest.json" "${version//./}" <<'PY' || return 1
import json, sys
with open(sys.argv[1], encoding="utf-8") as stream:
    version = json.load(stream)["version"]
assert (version["product"], version["arch"], version["version"]) == (
    "oss-cad-suite", "linux-x64", sys.argv[2])
PY
    observed="$(dotfiles_eda_exec "$payload" verilator --version)" || return 1
    [[ "$observed" == *664f8840e* ]] || return 1
    observed="$(dotfiles_eda_exec "$payload" sby --version)" || return 1
    [[ "$observed" == *b21f778* ]] || return 1
    observed="$(dotfiles_eda_exec "$payload" eqy --version)" || return 1
    [[ "$observed" == *d35005d* ]] || return 1
    observed="$(dotfiles_eda_exec "$payload" z3 --version)" || return 1
    [[ "$observed" == *"4.15.5"* ]] || return 1
    observed="$(dotfiles_eda_exec "$payload" yosys -V)" || return 1
    [[ "$observed" == *0aea618d4* ]] || return 1
    dotfiles_eda_exec "$payload" yosys-abc -c version >/dev/null || return 1
    observed="$(dotfiles_eda_exec "$payload" yosys -Q -m slang -p slang_version)" || return 1
    [[ "$observed" == *42710c788* ]] || return 1
    dotfiles_eda_exec "$payload" yosys -Q -m ghdl -p 'help ghdl' >/dev/null || return 1
    observed="$(dotfiles_eda_exec "$payload" ghdl --version)" || return 1
    [[ "$observed" == *caeeb5f29* ]] || return 1
    for tool in iverilog vvp vcd2fst; do
        [[ -x "$payload/bin/$tool" ]] || return 1
    done
}

# KLayout GUI/Ruby (nativo) y API Python (wheel fijado) son distintos.
dotfiles_eda_native_available() {
    local tool
    for tool in magic klayout netgen-lvs; do
        [[ -x "/usr/bin/$tool" ]] || return 1
    done
}

dotfiles_eda_native_exec() {
    local tool="$1" variant="$2" payload="$3"
    shift 3
    case "$tool" in magic|klayout|netgen-lvs|gtkwave) ;; *) die "Verificador nativo no aprobado: $tool" ;; esac
    [[ -x "/usr/bin/$tool" ]] || die "Falta proveedor nativo /usr/bin/$tool."
    if [[ -n "$variant" ]]; then
        dotfiles_eda_environment "/usr/bin:/bin" env PDK="$variant" PDK_ROOT="$payload" "/usr/bin/$tool" "$@"
    else
        dotfiles_eda_environment "/usr/bin:/bin" "/usr/bin/$tool" "$@"
    fi
}

dotfiles_eda_klayout_check() {
    local payload="$1" version="$2" python
    python="$(type -P python3)" || return 1
    dotfiles_eda_environment "/usr/bin:/bin" "$python" -I -B -c '
import sys
from pathlib import Path
assert sys.implementation.name == "cpython" and sys.version_info[:2] == (3, 12)
sys.path.insert(0, sys.argv[1])
import klayout.db as k
assert k.__version__ == sys.argv[2]
assert Path(k.__file__).resolve().is_relative_to(Path(sys.argv[1]).resolve())
' "$payload" "$version"
}

dotfiles_eda_klayout_run() {
    local payload="$1" python
    shift
    [[ $# -ge 1 && -f "$1" ]] || die "Uso: dotfiles eda klayout-python <script.py> [args]"
    python="$(type -P python3)" || die "Falta Python 3.12."
    dotfiles_eda_klayout_check "$payload" "$KLAYOUT_PY_VERSION" || die "ABI KLayout incompatible."
    dotfiles_eda_environment "/usr/bin:/bin" "$python" -I -B -c '
import runpy, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
sys.argv = sys.argv[2:]
sys.path.insert(1, str(Path(sys.argv[0]).resolve().parent))
runpy.run_path(sys.argv[0], run_name="__main__")
' "$payload" "$@"
}

dotfiles_orfs_payload_check() {
    local payload="$1"
    [[ -s "$payload/flow/Makefile" &&
       -s "$payload/flow/platforms/gf180/config.mk" &&
       -s "$payload/flow/platforms/sky130hd/config.mk" &&
       -s "$payload/etc/requirements-common_lock.txt" ]] || return 1
}

dotfiles_pdk_payload_check() {
    local module="$1" payload="$2" variant library corner base
    local -a variants corners
    case "$module" in
        pdk-gf180)
            variants=(gf180mcuA gf180mcuB gf180mcuC gf180mcuD)
            library=gf180mcu_fd_sc_mcu9t5v0
            corners=(tt_025C_5v00 ff_n40C_5v50 ss_125C_4v50) ;;
        pdk-sky130)
            variants=(sky130A sky130B)
            library=sky130_fd_sc_hd
            corners=(tt_025C_1v80) ;;
        *) return 1 ;;
    esac
    for variant in "${variants[@]}"; do
        base="$payload/$variant"
        [[ -s "$base/libs.tech/magic/$variant.tech" &&
           -s "$base/libs.tech/netgen/setup.tcl" &&
           -s "$base/libs.ref/$library/lef/$library.lef" &&
           -s "$base/libs.ref/$library/gds/$library.gds" &&
           -s "$base/libs.ref/$library/techlef/${library}__nom.tlef" &&
           -s "$base/libs.ref/$library/verilog/$library.v" &&
           -s "$base/libs.ref/$library/verilog/primitives.v" &&
           -s "$base/libs.ref/$library/cdl/$library.cdl" ]] || return 1
        for corner in "${corners[@]}"; do
            [[ -s "$base/libs.ref/$library/lib/${library}__$corner.lib" ]] || return 1
        done
    done
}

# Ruta absoluta de un payload administrado, no de un ejecutable arbitrario.
# El diario comprueba propiedad de active; doctor verifica toda la huella.
dotfiles_eda_payload() {
    local module="$1" verify="${2:-0}"
    dotfiles_state_paths
    dotfiles_artifact_paths_preflight "$module" 1
    dotfiles_artifact_active "$module" "$verify"
    [[ -n "$ART_INSTALLED" ]] || die "$module no preparado; consulta dotfiles plan."
    dotfiles_artifact_catalog "$module" "$(uname -m)" || die "Proveedor EDA no aprobado para esta arquitectura."
    [[ "$RECEIPT_VERSION" == "$ART_VERSION" && "$RECEIPT_SHA" == "$ART_SHA" && "$RECEIPT_URL" == "$ART_URL" ]] ||
        die "Recibo EDA distinto del catalogo."
    printf '%s\n' "$ART_INSTALLED/payload"
}

dotfiles_eda_dispatch() {
    local tool="${1:---help}" payload
    case "$tool" in
        --help|-h)
            printf '%s\n' 'Uso: dotfiles eda orfs-path' 'Uso: dotfiles eda <magic|klayout|netgen-lvs|gtkwave> [args]' 'Uso: dotfiles eda klayout-python <script.py> [args]' 'Uso: dotfiles eda pdk-tool <variante> <magic|klayout|netgen-lvs> [args]' 'Uso: dotfiles eda pdk <gf180|sky130>' 'Uso: dotfiles eda <verilator|iverilog|vvp|ghdl|sby|eqy|z3|yosys|yosys-abc|vcd2fst> [args]' 'La suite no modifica PATH ni bibliotecas globales.'
            return 0 ;;
        orfs-path)
            [[ $# == 1 ]] || die "Uso: dotfiles eda orfs-path"
            dotfiles_eda_payload orfs
            return $? ;;
        magic|klayout|netgen-lvs|gtkwave)
            (( EUID != 0 )) || die "Ejecuta EDA como usuario normal."
            shift
            dotfiles_eda_native_exec "$tool" "" "" "$@"
            return $? ;;
        pdk-tool)
            (( EUID != 0 )) || die "Ejecuta EDA como usuario normal."
            [[ $# -ge 3 ]] || die "Uso: dotfiles eda pdk-tool <variante> <herramienta> [args]"
            local variant="$2" native="$3" family
            case "$variant" in gf180mcu[ABCD]) family=gf180 ;; sky130[AB]) family=sky130 ;; *) die "Variante PDK desconocida." ;; esac
            shift 3
            case "$native" in magic|klayout|netgen-lvs) ;; *) die "Verificador PDK no aprobado." ;; esac
            payload="$(dotfiles_eda_payload "pdk-$family")" || return 1
            dotfiles_eda_native_exec "$native" "$variant" "$payload" "$@"
            return $? ;;
        klayout-python)
            (( EUID != 0 )) || die "Ejecuta EDA como usuario normal."
            shift
            payload="$(dotfiles_eda_payload klayout-python)" || return 1
            dotfiles_eda_klayout_run "$payload" "$@"
            return $? ;;
        openroad|sta)
            dotfiles_vlsi_gate openroad || die "Falta gate OpenROAD/OpenSTA."
            die "OpenROAD/OpenSTA: proveedor pendiente de validacion. $DOTFILES_VLSI_GATE_REASON" ;;
        pdk)
            [[ $# == 2 && ( "$2" == gf180 || "$2" == sky130 ) ]] || die "Uso: dotfiles eda pdk <gf180|sky130>"
            dotfiles_eda_payload "pdk-$2"
            return $? ;;
        verilator|iverilog|vvp|ghdl|sby|eqy|z3|yosys|yosys-abc|vcd2fst) ;;
        *) die "Herramienta EDA desconocida o no aprobada: $tool" ;;
    esac
    (( EUID != 0 )) || die "Ejecuta EDA como usuario normal."
    shift
    payload="$(dotfiles_eda_payload oss-cad)" || return 1
    dotfiles_eda_exec "$payload" "$tool" "$@"
}
