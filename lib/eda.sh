#!/usr/bin/env bash
# EDA: no exportar PATH ni bibliotecas al shell del usuario. Solo el hijo
# usa los wrappers y el loader incluidos en el mismo artefacto C4.
dotfiles_eda_exec() {
    local payload="$1" tool="$2"
    shift 2
    [[ -x "$payload/bin/$tool" && -f "$payload/bin/$tool" ]] || return 1
    env -u LD_LIBRARY_PATH -u LD_PRELOAD -u PYTHONPATH -u PYTHONHOME \
        -u GHDL_PREFIX -u VERILATOR_ROOT -u TCL_LIBRARY -u TK_LIBRARY \
        -u PDK -u PDK_ROOT -u BASH_ENV -u ENV -u PERL5LIB -u PERL5OPT \
        PATH="$payload/bin:/usr/bin:/bin" "$payload/bin/$tool" "$@"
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
            printf '%s\n' 'Uso: dotfiles eda <verilator|iverilog|vvp|ghdl|sby|eqy|z3|yosys|yosys-abc|vcd2fst> [args]' 'La suite no modifica PATH ni bibliotecas globales.'
            return 0 ;;
        verilator|iverilog|vvp|ghdl|sby|eqy|z3|yosys|yosys-abc|vcd2fst) ;;
        *) die "Herramienta EDA desconocida o no aprobada: $tool" ;;
    esac
    (( EUID != 0 )) || die "Ejecuta EDA como usuario normal."
    shift
    payload="$(dotfiles_eda_payload oss-cad)" || return 1
    dotfiles_eda_exec "$payload" "$tool" "$@"
}
