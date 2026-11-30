"""Geometrías didácticas y una celda vendorizada de ORFS, no un diseño fabricable."""
import re
import sys
from pathlib import Path
import klayout.db as db

orfs = Path(sys.argv[1]) / "flow/platforms/sky130hd"
out = Path(sys.argv[2])
# Regla m1.1 de deck ORFS, ancho mínimo 0.14um.
for name, width in (("good", 500), ("bad", 100)):
    layout = db.Layout()
    layout.dbu = 0.001
    top = layout.create_cell("rect")
    top.shapes(layout.layer(68, 20)).insert(db.Box(0, 0, width, 1000))
    layout.write(str(out / f"{name}.gds"))
# Tomar GDS/CDL del MISMO commit ORFS. No usar CDL de Ciel.
name = "sky130_fd_sc_hd__inv_1"
layout = db.Layout()
layout.read(str(orfs / "gds/sky130_fd_sc_hd.gds"))
cell = layout.cell(name)
options = db.SaveLayoutOptions()
options.select_cell(cell.cell_index())
layout.write(str(out / "inv.gds"), options)
cdl = (orfs / "cdl/sky130hd.cdl").read_text()
match = re.search(r"^\.SUBCKT " + name + r"\b.*?^\.ENDS[^\n]*", cdl, re.M | re.S | re.I)
assert match
text = match[0] + "\n"
(out / "inv.cdl").write_text(text)
# Eliminar un transistor en copia del esquema de prueba.
lines = text.splitlines()
i = next(i for i, l in enumerate(lines) if l.strip() and l.strip()[0].upper() == "M")
del lines[i]
(out / "bad-inv.cdl").write_text("\n".join(lines) + "\n")
