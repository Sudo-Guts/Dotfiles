#!/usr/bin/env bash
# Laboratorio VLSI: preparar artefactos C4 sin instalar Core.
# Uso: bash tests/vlsi/lab.sh /ruta/laboratorio prepare oss-cad
#      bash tests/vlsi/lab.sh /ruta/laboratorio eda yosys -V
# Requiere un directorio dedicado, privado, creado por el usuario (mktemp -d).
# No es un sandbox de seguridad: HOME/XDG separados no confinan procesos.
# No instala paquetes APT, no llama install/update ni modifica gates.
set -Eeuo pipefail

fail() { printf '[error] VLSI lab: %s\n' "$*" >&2; exit 1; }

(( EUID != 0 )) || fail "Ejecuta como usuario normal."
(( $# >= 3 )) || fail "Uso: lab.sh <directorio absoluto> prepare <modulo> | eda <herramienta> [args]"
lab="$1"
action="$2"
shift 2
case "$action" in
    prepare)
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
    *) fail "Operacion desconocida." ;;
esac

repo="$(cd -- "$(dirname -- "$0")/../.." && pwd -P)"
[[ "$lab" == /* && ! "$lab" =~ [[:cntrl:]] && -d "$lab" && ! -L "$lab" && -O "$lab" ]] ||
    fail "Se requiere un directorio absoluto, propio y no simbolico."
[[ "$(realpath -e -- "$lab")" == "$lab" ]] || fail "Usa la ruta canonica del laboratorio."
[[ "$(stat -c %a -- "$lab")" == 700 ]] || fail "El laboratorio debe tener permisos 700."
real_home="$(realpath -e -- "$HOME")"
[[ "$lab" != "$real_home" && "$lab" != / &&
   "$lab" != "$repo" && "$lab" != "$repo/"* && "$repo" != "$lab/"* ]] ||
    fail "El laboratorio debe quedar fuera del repositorio y separado de HOME."
# Evitar seleccionar un HOME real u otro directorio privado no dedicado.
marker="$lab/.guts-vlsi-lab"
if [[ ! -e "$marker" && ! -L "$marker" ]]; then
    [[ "$action" == prepare && -z "$(find "$lab" -mindepth 1 -maxdepth 1 -print -quit)" ]] ||
        fail "Usa un directorio nuevo y vacio creado con mktemp -d."
    (umask 077; set -o noclobber; printf 'GUTS-VLSI-LAB-1\n' > "$marker")
fi
[[ -f "$marker" && ! -L "$marker" && -O "$marker" &&
   "$(cat -- "$marker")" == GUTS-VLSI-LAB-1 ]] || fail "Marcador de laboratorio invalido."

umask 077
for name in home state config data cache; do
    path="$lab/$name"
    [[ ! -L "$path" ]] || fail "Directorio simbolico: $path"
    if [[ "$action" == prepare && ! -e "$path" ]]; then mkdir -- "$path"; fi
    [[ -d "$path" && -O "$path" && "$(stat -c %a -- "$path")" == 700 ]] ||
        fail "Directorio de laboratorio incompatible: $path"
done
export HOME="$lab/home" XDG_STATE_HOME="$lab/state" XDG_CONFIG_HOME="$lab/config"
export XDG_DATA_HOME="$lab/data" XDG_CACHE_HOME="$lab/cache"
export PATH=/usr/bin:/bin
unset DOTFILES_VALIDATE_LIVE_ROOT DOTFILES_UPDATE DOTFILES_OPERATION DOTFILES_OPERATION_COMMIT DOTFILES_OPERATION_PREVIOUS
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
dotfiles_artifact_install "$1"
