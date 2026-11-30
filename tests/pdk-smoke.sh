#!/usr/bin/env bash
# Mapeo a bibliotecas Ciel y GLS funcional; no afirma signoff ni SDF.
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
eda() { bash "$repo/bin/dotfiles" eda "$@"; }
for family in gf180 sky130; do
  case "$family" in
    gf180) variant=gf180mcuC; library=gf180mcu_fd_sc_mcu9t5v0; corner=tt_025C_5v00 ;;
    sky130) variant=sky130A; library=sky130_fd_sc_hd; corner=tt_025C_1v80 ;;
  esac
  base="$(eda pdk "$family")/$variant/libs.ref/$library"
  liberty="$base/lib/$library"'__'"$corner.lib"
  mkdir "$work/$family"
  cp "$repo/tests/vlsi/"{counter.v,tb.v} "$work/$family/"
  cd "$work/$family"
  # Rutas del proveedor pueden tener espacios; Yosys usa comillas propias.
  eda yosys -Q -p "read_liberty -lib \"$liberty\"; read_verilog counter.v; synth -top counter; dfflibmap -liberty \"$liberty\"; abc -liberty \"$liberty\"; clean; check -assert; write_verilog -noattr mapped.v"
  grep -q "$library"'__' mapped.v
  eda iverilog -g2012 -DFUNCTIONAL '-DUNIT_DELAY=#0' -s tb -o gate.vvp "$base/verilog/primitives.v" "$base/verilog/$library.v" mapped.v tb.v
  eda vvp gate.vvp | tee gls.log
  grep -Fx 'COUNTER PASS' gls.log
  printf '%s: mapeo y GLS funcional OK\n' "$variant"
done
