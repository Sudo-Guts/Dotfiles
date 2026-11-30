#!/usr/bin/env bash
# Sólo laboratorio de validación. No adopta binarios externos en Core.
set -Eeuo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
stage="${1:-}"
tech="${TECHNOLOGY:-gf180}"
dotfiles="${DOTFILES:-dotfiles}"

die() { printf '[direct-vlsi] %s\n' "$*" >&2; exit 1; }

verify_tool() {
    local exe="$1" digest="$2"
    [[ "$exe" == /* && -f "$exe" && -x "$exe" && "$digest" =~ ^[0-9a-f]{64}$ ]] ||
        die "Se requiere ruta absoluta y SHA-256 del proveedor externo verificado."
    [[ "$(sha256sum -- "$exe" | awk '{print $1}')" == "$digest" ]] ||
        die "SHA-256 del ejecutable no coincide."
}

if [[ "$stage" == audit ]]; then
    [[ "$tech" == gf180 || "$tech" == sky130 ]] || die "Tecnología desconocida."
    pdk="$("$dotfiles" eda pdk "$tech")"
    exec python3 -B "$here/audit_views.py" "$tech" "$pdk"
fi

[[ "$tech" == gf180 ]] || die "Sólo GF180 C es candidato físico; SKY130 pendiente."
(( EUID != 0 )) || die "Ejecuta la validación como usuario normal."
case "$stage" in
    floorplan|placement|cts|routing|sta)
        verify_tool "${OPENROAD_EXE:-}" "${OPENROAD_SHA256:-}" ;;
    gds)
        verify_tool "${PYTHON_EXE:-}" "${PYTHON_SHA256:-}"
        [[ "${STREAM_SCRIPT:-}" == /* && -f "$STREAM_SCRIPT" ]] ||
            die "Falta stream_out.py de la revisión LibreLane fijada."
        [[ "$(sha256sum -- "$STREAM_SCRIPT" | awk '{print $1}')" == 0c8cf2732cb72091e25189fbca24d15790f368453f8035db1882b1d5939e994d ]] ||
            die "stream_out.py no coincide con el script upstream fijado." ;;
    drc|lvs)
        verify_tool "${KLAYOUT_EXE:-}" "${KLAYOUT_SHA256:-}" ;;
    *) die "Etapa desconocida." ;;
esac
[[ "${RUN:-}" == /* && -d "$RUN" && ! -L "$RUN" && -d "$RUN/input" && ! -L "$RUN/input" ]] ||
    die "RUN debe ser un directorio absoluto de laboratorio, con input/."
run="$(realpath -e -- "$RUN")"
[[ -f "$run/input.sha256" && ! -L "$run/input.sha256" &&
   -f "$run/input/mapped.v" && ! -L "$run/input/mapped.v" &&
   -f "$run/input/counter.sdc" && ! -L "$run/input/counter.sdc" ]] ||
    die "Faltan entradas regulares o input.sha256; usa lab.sh counter."
mapfile -t hashes < "$run/input.sha256"
[[ ${#hashes[@]} == 2 &&
   "${hashes[0]}" =~ ^[0-9a-f]{64}[[:blank:]][[:blank:]]input/mapped\.v$ &&
   "${hashes[1]}" =~ ^[0-9a-f]{64}[[:blank:]][[:blank:]]input/counter\.sdc$ ]] ||
    die "Manifiesto de entrada invalido."
(cd -- "$run"; sha256sum --check --strict --status input.sha256) ||
    die "SHA-256 de entradas no coincide; conserva RUN y prepara otro."
pdk="$("$dotfiles" eda pdk gf180)"
if [[ "$stage" == floorplan ]]; then
    [[ -f "$run/input/mapped.v" && ! -L "$run/input/mapped.v" ]] || die "Falta netlist mapeada regular."
    python3 -B "$here/audit_views.py" gf180 "$pdk" --netlist "$run/input/mapped.v"
fi
cd "$run"
# Variables sólo para el proceso de validación, nunca al shell del usuario.
export GUTS_DIRECT_TECH=gf180 GUTS_DIRECT_PDK_ROOT="$pdk" GUTS_DIRECT_RUN="$run"
case "$stage" in
    floorplan|placement|cts|routing|sta)
        exec "$OPENROAD_EXE" -no_init -exit "$here/$stage.tcl" ;;
    gds|drc|lvs)
        tclsh "$here/signoff.tcl" "$stage"
        python3 -B "$here/check_signoff.py" "$run" "$stage" ;;
esac
