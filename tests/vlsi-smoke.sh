#!/usr/bin/env bash
# Prueba funcional explícita: sin descargas, requiere OSS-1 administrado.
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
cp -- "$repo/tests/vlsi/"{counter.v,tb.v,counter.sby,counter.eqy,formal.v,counter.vhd} "$work/"
cd "$work"
eda() { bash "$repo/bin/dotfiles" eda "$@"; }
eda verilator --lint-only --top-module counter counter.v
eda iverilog -g2012 -s tb -o rtl.vvp counter.v tb.v
eda vvp rtl.vvp | tee rtl.log
grep -Fx 'COUNTER PASS' rtl.log
eda yosys -Q -p 'read_verilog counter.v; synth -top counter; write_verilog -noattr mapped.v'
eda iverilog -g2012 -s tb -o gls.vvp mapped.v tb.v
eda vvp gls.vvp | tee gls.log
grep -Fx 'COUNTER PASS' gls.log
eda sby -f counter.sby
eda eqy -f counter.eqy
eda yosys -Q -m slang -p 'read_slang --top counter counter.v; synth -top counter'
eda ghdl -a --std=08 counter.vhd
eda yosys -Q -m ghdl -p 'ghdl --std=08 counter.vhd -e counter_vhdl; synth -top counter_vhdl'
eda vcd2fst counter.vcd counter.fst
test -s counter.fst
# Mutación de un diseño didáctico local: la simulación y equivalencia
# deben detectar el incremento equivocado, no solo existir un reporte.
sed "s/1'b1/2'd2/" counter.v > bad.v
eda iverilog -g2012 -s tb -o bad.vvp bad.v tb.v
if eda vvp bad.vvp > bad-sim.log 2>&1; then
    printf 'Error: simulacion no detecto el contador incorrecto.\n' >&2
    exit 1
fi
grep -F 'COUNTER FAIL' bad-sim.log
sed 's/read_verilog mapped.v/read_verilog bad.v/' counter.eqy > bad.eqy
if eda eqy -f bad.eqy > bad-lec.log 2>&1; then
    printf 'Error: EQY no detecto la inequivalencia.\n' >&2
    exit 1
fi
grep -E 'FAIL|Failed to prove' bad-lec.log
sed 's/counter.v/bad.v/g' counter.sby > bad.sby
if eda sby -f bad.sby > bad-formal.log 2>&1; then
    printf 'Error: SBY no detecto la propiedad falsa.\n' >&2
    exit 1
fi
grep -E 'DONE \(FAIL|Status: failed' bad-formal.log
printf 'V1–V3: lint, RTL, GLS, FPV, LEC, Slang, GHDL y pruebas negativas OK.\n'
