#!/usr/bin/env python3
"""Inspección real con KLayout Python C4: no equivale a DRC ni LVS."""
import tempfile
from pathlib import Path
import sys

import klayout.db as k


def inspect(payload, variant, library, cell_name, required_labels):
    path = Path(payload) / variant / "libs.ref" / library / "gds" / (library + ".gds")
    layout = k.Layout()
    layout.read(str(path))
    cell = layout.cell(library + "__" + cell_name)
    if cell is None or cell.bbox().empty():
        raise ValueError(f"Celda ausente o sin geometría: {cell_name}")
    labels = set()
    for info in layout.layer_infos():
        for shape in cell.shapes(layout.layer(info)).each():
            if shape.is_text():
                labels.add((info.layer, info.datatype, shape.text.string))
    observed = {label for _, _, label in labels}
    if not required_labels <= observed:
        raise ValueError(f"Etiquetas esperadas ausentes en {cell.name}")
    print(variant, "celdas=", layout.cells(), "dbu=", layout.dbu,
          "bbox=", cell.bbox(), "celda=", cell.name)
    print("Etiquetas directas:", sorted(labels))
    return observed


def main(gf, sky):
    print("KLayout Python", k.__version__)
    endcap = inspect(gf, "gf180mcuC", "gf180mcu_fd_sc_mcu9t5v0", "endcap", {"VDD", "VSS"})
    print("GF180 endcap, etiquetas directas VNW/VPW:", sorted(endcap & {"VNW", "VPW"}))
    inspect(sky, "sky130A", "sky130_fd_sc_hd", "inv_1", {"A", "Y", "VPWR", "VGND", "VPB", "VNB"})
    # Negativa de parser, no prueba de un deck DRC.
    with tempfile.TemporaryDirectory(prefix="guts-gds-invalid-") as tmp:
        broken = Path(tmp) / "bad.gds"
        broken.write_bytes(b"invalid GDS")
        try:
            k.Layout().read(str(broken))
        except Exception:
            print("GDS corrupto rechazado.")
        else:
            raise ValueError("KLayout aceptó el archivo GDS inválido")
    print("Inspección de geometría y etiquetas OK; DRC/LVS pendientes.")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Uso: inspect_geometry.py <payload GF180> <payload SKY130>")
    main(*sys.argv[1:])
