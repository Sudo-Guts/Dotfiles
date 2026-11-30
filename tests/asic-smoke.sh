#!/usr/bin/env bash
# Prueba real: proveedores EDA y PDK ya preparados; nunca instala.
set -Eeuo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
project="$work/Project con espacios"
mkdir -p "$project"/{RTL,SIM,C0DE,ISE}
cp -a "$repo/templates/ASIC" "$project/ASIC"
cp "$repo/tests/vlsi/counter.v" "$project/RTL/counter.v"
cp "$repo/tests/vlsi/tb.v" "$project/SIM/tb.v"
make -C "$project/ASIC" DOTFILES="$repo/bin/dotfiles" lint sim fpv synth lec gls TECHNOLOGY=gf180
make -C "$project/ASIC" DOTFILES="$repo/bin/dotfiles" synth gls TECHNOLOGY=sky130
count=$(find "$project/ASIC/build" -type f | wc -l)
if make -C "$project/ASIC" DOTFILES="$repo/bin/dotfiles" floorplan; then
  echo "ERROR: objetivo físico sin proveedor aprobado" >&2
  exit 1
fi
test "$count" -eq "$(find "$project/ASIC/build" -type f | wc -l)"
# Un contador incorrecto no puede obtener un PASS de simulación.
good=$(find "$project/ASIC/build/gf180" -path '*/sim-*/counter.vcd' -type f)
test -f "$good"
digest=$(sha256sum "$good")
sed -i "s/q + 1'b1/q + 2'd2/" "$project/RTL/counter.v"
if make -C "$project/ASIC" DOTFILES="$repo/bin/dotfiles" sim > "$work/bad.log" 2>&1; then
  echo "ERROR: simulación incorrecta aceptada" >&2
  exit 1
fi
grep -F 'COUNTER FAIL' "$work/bad.log"
test "$digest" = "$(sha256sum "$good")"
echo 'ASIC COUNTER PASS'
