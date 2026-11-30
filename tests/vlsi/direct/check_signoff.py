#!/usr/bin/env python3
"""Control elemental de reportes del laboratorio, no certificación de signoff."""
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
from audit_views import gds_names


def regular(path):
    if path.is_symlink() or not path.is_file() or path.stat().st_size == 0:
        raise ValueError(f"Falta salida: {path}")
    return path


def check(run, stage):
    root = run / stage
    if stage == "gds":
        if "counter" not in gds_names(regular(root / "design.gds")):
            raise ValueError("GDS sin celda counter")
    elif stage == "drc":
        report = ET.parse(regular(root / "design.lyrdb")).getroot()
        if report.tag != "report-database" or report.find("items") is None:
            raise ValueError("DRC sin estructura de reporte")
        if report.findall(".//items/item"):
            raise ValueError("DRC con violaciones")
    elif stage == "lvs":
        regular(root / "design.lvsdb")
        regular(root / "extracted.cir")
        log = regular(root / "tool.log").read_text()
        if log.count("INFO : Congratulations! Netlists match.") != 1 or "Netlists don't match" in log:
            raise ValueError("LVS no acredita comparación positiva")
    else:
        raise ValueError("Etapa desconocida")
    (root / "CHECKED").open("x").close()
    print(f"{stage}: reporte básico inspeccionado; falta revisión funcional integral.")


if __name__ == "__main__":
    try:
        check(Path(sys.argv[1]).resolve(strict=True), sys.argv[2])
    except (ValueError, OSError, ET.ParseError, IndexError) as error:
        print(f"[signoff] {error}", file=sys.stderr)
        sys.exit(1)
