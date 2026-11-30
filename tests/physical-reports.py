#!/usr/bin/env python3
"""Control estricto de evidencia DRC/LVS SKY130 para ORFS fijado; no certifica STA."""
import argparse
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET


def regular(path):
    if path.is_symlink() or not path.is_file() or path.stat().st_size == 0:
        raise ValueError(f"Falta evidencia regular no vacía: {path}")
    return path


def check(run, platform, design, variant):
    if platform != "sky130hd":
        raise ValueError("Sin deck DRC/LVS aprobado en ORFS gf180; no se valida signoff")
    for name in (design, variant):
        if not re.fullmatch(r"[A-Za-z0-9_-]+", name):
            raise ValueError("Nombre de diseño o variante inválido")
    relative = Path(platform) / design / variant
    results = run / "results" / relative
    reports = run / "reports" / relative
    logs = run / "logs" / relative
    for suffix in ("gds", "v", "odb", "sdc", "spef"):
        regular(results / f"6_final.{suffix}")
    regular(logs / "6_report.log")
    drc = ET.parse(regular(reports / "6_drc.lyrdb")).getroot()
    if drc.tag != "report-database" or drc.find("items") is None:
        raise ValueError("DRC sin estructura de reporte KLayout")
    if drc.findall(".//items/item"):
        raise ValueError("DRC registra violaciones")
    drc_log = regular(logs / "6_drc.log").read_text()
    if re.findall(r"Total violations:\s*(\d+)", drc_log) != ["0"]:
        raise ValueError("DRC sin confirmación inequívoca de cero violaciones")
    regular(reports / "6_lvs.lvsdb")
    lvs_log = regular(logs / "6_lvs.log").read_text()
    if (lvs_log.count("INFO : Congratulations! Netlists match.") != 1
            or "Netlists don't match" in lvs_log or "ERROR :" in lvs_log):
        raise ValueError("LVS no acredita comparación satisfactoria")
    print("DRC/LVS SKY130: evidencia de reporte satisfactoria.")
    print("Pendiente: revisar netlist, lvsdb, STA, LEC/GLS posruta y coherencia de vistas.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run", type=Path)
    parser.add_argument("platform", choices=("gf180", "sky130hd"))
    parser.add_argument("--design", default="counter")
    parser.add_argument("--variant", default="base")
    args = parser.parse_args()
    try:
        check(args.run.resolve(strict=True), args.platform, args.design, args.variant)
    except (OSError, ValueError, ET.ParseError) as error:
        print(f"[physical-reports] {error}", file=sys.stderr)
        sys.exit(1)
