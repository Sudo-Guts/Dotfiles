#!/usr/bin/env bash
# Laboratorio VLSI: preparar artefactos C4 sin instalar Core.
# Uso: bash tests/vlsi/lab.sh /ruta/laboratorio prepare oss-cad
#      bash tests/vlsi/lab.sh /ruta/laboratorio verify oss-cad
#      bash tests/vlsi/lab.sh /ruta/laboratorio eda yosys -V
#      bash tests/vlsi/lab.sh /ruta/laboratorio smoke asic
#      bash tests/vlsi/lab.sh /ruta/laboratorio counter gf180
# Requiere un directorio dedicado, privado, creado por el usuario (mktemp -d).
# No es un sandbox de seguridad: HOME/XDG separados no confinan procesos.
# No instala paquetes APT, no llama install/update ni modifica gates.
set -Eeuo pipefail

fail() { printf '[error] VLSI lab: %s\n' "$*" >&2; exit 1; }

export PATH=/usr/bin:/bin

(( EUID != 0 )) || fail "Ejecuta como usuario normal."
(( $# >= 3 )) || fail "Uso: lab.sh <directorio absoluto> prepare|verify <modulo> | eda <herramienta> [args] | smoke <logical|pdk|asic> | counter <gf180|sky130>"
lab="$1"
action="$2"
shift 2
case "$action" in
    prepare|verify)
        [[ $# == 1 ]] || fail "Selecciona un solo modulo."
        case "$1" in
            oss-cad|pdk-gf180|pdk-sky130|klayout-python) ;;
            *) fail "Modulo no aprobado para el laboratorio." ;;
        esac
        ;;
    eda)
        case "$1" in
            yosys|yosys-abc|iverilog|vvp|verilator|ghdl|sby|eqy|z3|vcd2fst|pdk|klayout-python) ;;
            *) fail "Herramienta no contemplada en esta fase del laboratorio." ;;
        esac
        ;;
    smoke)
        [[ $# == 1 ]] || fail "Selecciona una prueba."
        case "$1" in logical|pdk|asic) ;; *) fail "Prueba desconocida." ;; esac
        ;;
    counter)
        [[ $# == 1 && ( "$1" == gf180 || "$1" == sky130 ) ]] || fail "Selecciona gf180 o sky130."
        ;;
    *) fail "Operacion desconocida." ;;
esac

repo="$(cd -- "$(dirname -- "$0")/../.." && pwd -P)"
[[ "$lab" == /* && ! "$lab" =~ [[:cntrl:]] && -d "$lab" && ! -L "$lab" && -O "$lab" ]] ||
    fail "Se requiere un directorio absoluto, propio y no simbolico."
[[ "$(realpath -e -- "$lab")" == "$lab" ]] || fail "Usa la ruta canonica del laboratorio."
[[ "$(stat -c %a -- "$lab")" == 700 ]] || fail "El laboratorio debe tener permisos 700."
real_home="$(realpath -e -- "$HOME")"
[[ "$lab" != "$real_home" && "$lab" != / &&
   "$real_home" != "$lab/"* && "$lab" != "$repo" && "$lab" != "$repo/"* && "$repo" != "$lab/"* ]] ||
    fail "El laboratorio debe quedar fuera del repositorio y separado de HOME."
# Evitar seleccionar un HOME real u otro directorio privado no dedicado.
marker="$lab/.guts-vlsi-lab"
if [[ ! -e "$marker" && ! -L "$marker" ]]; then
    [[ "$action" == prepare && -z "$(find "$lab" -mindepth 1 -maxdepth 1 -print -quit)" ]] ||
        fail "Usa un directorio nuevo y vacio creado con mktemp -d."
    (umask 077; set -o noclobber; printf 'GUTS-VLSI-LAB-1\n' > "$marker")
fi
[[ -f "$marker" && ! -L "$marker" && -O "$marker" &&
   "$(stat -c %a -- "$marker")" == 600 && "$(stat -c %h -- "$marker")" == 1 &&
   "$(cat -- "$marker")" == GUTS-VLSI-LAB-1 ]] || fail "Marcador de laboratorio invalido."

umask 077
# Primero validar todos los objetos preexistentes, después crear los faltantes.
for name in home state config data cache tmp runtime; do
    path="$lab/$name"
    [[ ! -L "$path" ]] || fail "Directorio simbolico: $path"
    if [[ ! -e "$path" ]]; then
        [[ "$action" == prepare ]] || fail "Falta $name; ejecuta prepare para completar el laboratorio."
        continue
    fi
    [[ -d "$path" && -O "$path" && "$(stat -c %a -- "$path")" == 700 ]] ||
        fail "Directorio de laboratorio incompatible: $path"
done
if [[ "$action" == prepare ]]; then
    for name in home state config data cache tmp runtime; do
        [[ -d "$lab/$name" ]] || mkdir -- "$lab/$name"
    done
fi
export HOME="$lab/home" XDG_STATE_HOME="$lab/state" XDG_CONFIG_HOME="$lab/config"
export XDG_DATA_HOME="$lab/data" XDG_CACHE_HOME="$lab/cache"
export TMPDIR="$lab/tmp" XDG_RUNTIME_DIR="$lab/runtime"
unset DOTFILES_VALIDATE_LIVE_ROOT DOTFILES_UPDATE DOTFILES_OPERATION DOTFILES_OPERATION_COMMIT DOTFILES_OPERATION_PREVIOUS
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
unset GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
unset LD_LIBRARY_PATH LD_PRELOAD PYTHONPATH PYTHONHOME BASH_ENV ENV PDK PDK_ROOT GHDL_PREFIX VERILATOR_ROOT TCL_LIBRARY TK_LIBRARY PERL5LIB PERL5OPT
if [[ "$action" == eda ]]; then
    exec bash "$repo/bin/dotfiles" eda "$@"
fi

cd -- "$repo"
source lib/common.sh
source lib/platform.sh
source lib/state.sh
source lib/links.sh
source lib/artifacts.sh
verify_artifacts() {
    dotfiles_state_paths
    local module
    for module in "$@"; do
        dotfiles_artifact_status "$module" 1
        [[ -n "$ART_INSTALLED" ]] || fail "Artefacto no preparado: $module."
    done
}

# Preparar un contador reproducible sin ejecutar etapas físicas.
# Conservar el proyecto y pruebas incluso si una herramienta falla.
prepare_counter() {
    local tech="$1" runs="$lab/runs" run check
    local -a checks
    [[ ! -L "$runs" ]] || fail "Directorio runs simbolico."
    if [[ ! -e "$runs" ]]; then mkdir -- "$runs"; fi
    [[ -d "$runs" && -O "$runs" && "$(stat -c %a -- "$runs")" == 700 ]] ||
        fail "Directorio runs incompatible."
    run="$(mktemp -d -- "$runs/$tech-counter.XXXXXXXX")"
    printf 'Ejecucion: %s\n' "$run"
    mkdir -p -- "$run/input" "$run/project/RTL" "$run/project/SIM"
    cp -a -- "$repo/templates/ASIC" "$run/project/ASIC"
    cp -- "$repo/tests/vlsi/counter.v" "$run/project/RTL/counter.v"
    cp -- "$repo/tests/vlsi/tb.v" "$run/project/SIM/tb.v"
    make -C "$run/project/ASIC" DOTFILES="$repo/bin/dotfiles" TECHNOLOGY="$tech" check 2>&1 |
        tee "$run/check.log"
    shopt -s nullglob
    checks=("$run/project/ASIC/build/$tech"/check-*)
    (( ${#checks[@]} == 1 )) || fail "No se obtuvo una ejecucion check unica."
    check="${checks[0]}"
    [[ -s "$check/mapped.v" && -f "$check/proof-generic/PASS" && -f "$check/proof-mapped/PASS" ]] ||
        fail "Faltan netlist o pruebas de equivalencia."
    cp -- "$check/mapped.v" "$run/input/mapped.v"
    cp -- "$repo/tests/vlsi/direct/counter.sdc" "$run/input/counter.sdc"
    (cd -- "$run"; sha256sum input/mapped.v input/counter.sdc > input.sha256)
    COUNTER_RUN="$run"
}

case "$action" in
    prepare) dotfiles_artifact_install "$1" ;;
    verify) verify_artifacts "$1" ;;
    smoke)
        modules=(oss-cad)
        [[ "$1" == logical ]] || modules+=(pdk-gf180 pdk-sky130)
        verify_artifacts "${modules[@]}"
        case "$1" in
            logical) smoke_script=vlsi-smoke.sh ;;
            pdk) smoke_script=pdk-smoke.sh ;;
            asic) smoke_script=asic-smoke.sh ;;
        esac
        smoke_rc=0
        bash "$repo/tests/$smoke_script" || smoke_rc=$?
        verify_artifacts "${modules[@]}"
        exit "$smoke_rc"
        ;;
    counter)
        verify_artifacts oss-cad "pdk-$1"
        prepare_counter "$1"
        verify_artifacts oss-cad "pdk-$1"
        printf 'RUN=%s\n' "$COUNTER_RUN"
        ;;
esac
