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
make -C "$project/ASIC" DOTFILES="$repo/bin/dotfiles" check TECHNOLOGY=gf180
make -C "$project/ASIC" DOTFILES="$repo/bin/dotfiles" check TECHNOLOGY=sky130
# Ambos LEC se probaron sobre el mismo par de netlists que GLS.
for tech in gf180 sky130; do
  check=$(find "$project/ASIC/build/$tech" -maxdepth 1 -type d -name 'check-*')
  test -f "$check/proof-generic/PASS"
  test -f "$check/proof-mapped/PASS"
  original=$(sha256sum "$check/mapped.v")
  for kind in changed missing; do
    negative="$work/$tech-$kind"
    mkdir "$negative"
    cp "$check/equivalence-mapped.eqy" "$check/mapped.v" "$negative/"
    python3 - "$negative/mapped.v" "$kind" <<'PYTEST'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
s = p.read_text()
if sys.argv[2] == "changed":
    s, n = re.subn(r"\.D\([^)]*\)", ".D(1'b0)", s, count=1)
else:
    s, n = re.subn(r"(?m)^(  )(?:gf180mcu_fd_sc_mcu9t5v0|sky130_fd_sc_hd)__\w+ ", r"\1missing_model ", s, count=1)
assert n == 1
p.write_text(s)
PYTEST
    rc=0
    (cd "$negative"; "$repo/bin/dotfiles" eda eqy -d proof equivalence-mapped.eqy) > "$negative/log" 2>&1 || rc=$?
    test "$rc" -ne 0
    if [[ "$kind" == changed ]]; then
      grep -E 'DONE \(FAIL, rc=2\)' "$negative/log"
    else
      grep -i 'missing_model' "$negative/log"
    fi
    test "$original" = "$(sha256sum "$check/mapped.v")"
  done
done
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
run=$(basename "$(dirname "$good")")
good_hash=$(sha256sum "$good" | awk '{print $1}')
make -C "$project/ASIC" clean TECHNOLOGY=gf180 RUN="$run"
archived="$project/ASIC/build/archive/gf180/$run/run/counter.vcd"
test "$good_hash" = "$(sha256sum "$archived" | awk '{print $1}')"
test ! -e "$good"
echo 'ASIC COUNTER PASS'
