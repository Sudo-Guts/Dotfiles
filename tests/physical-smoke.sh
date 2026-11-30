#!/usr/bin/env bash
# Ejecuta decks Python reales SKY130 de ORFS, sin mezclar PDK Ciel.
# Prueba de reglas/celda, NO signoff RTL-to-GDSII ni DRC/LVS GF180.
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
eda() { bash "$repo/bin/dotfiles" eda "$@"; }
orfs="$(eda orfs-path)"
eda klayout-python "$repo/tests/physical/fixtures.py" "$orfs" "$work"
for kind in good bad; do
    eda klayout-python "$orfs/flow/util/klayout_drc.py" \
        --deck "$orfs/flow/platforms/sky130hd/drc/sky130hd_drc.py" \
        --in-gds "$work/$kind.gds" --report-file "$work/$kind.lyrdb" > "$work/$kind.log" 2>&1
    grep 'Total violations:' "$work/$kind.log"
done
python3 - "$work" <<'PY'
from pathlib import Path
import sys, xml.etree.ElementTree as ET
root = Path(sys.argv[1])
def categories(name):
    return [item.findtext("category", "").strip("'") for item in ET.parse(root / (name + ".lyrdb")).findall(".//items/item")]
good, bad = categories("good"), categories("bad")
print("DRC items:", len(good), len(bad), "m1.1:", good.count("m1.1"), bad.count("m1.1"))
assert "m1.1" not in good and "m1.1" in bad
PY
for kind in inv bad-inv; do
    eda klayout-python "$orfs/flow/util/klayout_lvs.py" \
        --deck "$orfs/flow/platforms/sky130hd/lvs/sky130hd_lvs.py" \
        --in-gds "$work/inv.gds" --cdl-file "$work/$kind.cdl" \
        --top-cell sky130_fd_sc_hd__inv_1 --report-file "$work/$kind.lvsdb" > "$work/$kind.log" 2>&1
    grep -E 'Netlists match|Netlists don.t match' "$work/$kind.log"
done
grep -F "Netlists match" "$work/inv.log"
grep -F "Netlists don't match" "$work/bad-inv.log"
printf 'SKY130 ORFS: prueba positiva/negativa de DRC (m1.1) y LVS de celda.\n'
