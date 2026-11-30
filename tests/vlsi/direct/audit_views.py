#!/usr/bin/env python3
"""Inventario de vistas de Open PDKs; no sustituye verificación física."""
import argparse
from pathlib import Path
import os
import re
import struct
import subprocess
import sys


def gds_names(path):
    names = set()
    endlib = False
    with path.open("rb") as stream:
        while header := stream.read(4):
            if len(header) != 4 or endlib:
                raise ValueError(f"GDS truncado o datos tras ENDLIB: {path}")
            length, kind, dtype = struct.unpack(">HBB", header)
            if length < 4 or length % 2:
                raise ValueError(f"Registro GDS inválido: {path}")
            data = stream.read(length - 4)
            if len(data) != length - 4:
                raise ValueError(f"GDS truncado: {path}")
            if kind == 6:
                if dtype != 6:
                    raise ValueError("STRNAME inválido")
                names.add(data.rstrip(b"\0").decode("ascii"))
            elif kind == 4:
                endlib = True
    if not endlib or not names:
        raise ValueError(f"GDS sin biblioteca completa: {path}")
    return names


def lef_macros(path):
    return {
        m[1]: set(re.findall(r"^\s*PIN\s+(\S+)", m[2], re.M))
        for m in re.finditer(r"^MACRO\s+(\S+)\s*\n(.*?)^END\s+\1\b",
                             path.read_text(), re.M | re.S)
    }


def read_config(family, payload):
    source = Path(__file__).with_name("audit.tcl").resolve()
    env = dict(os.environ, GUTS_DIRECT_TECH=family, GUTS_DIRECT_PDK_ROOT=str(payload))
    # No se hereda configuración de otras variantes.
    env.pop("PDK_ROOT", None)
    env.pop("PDK", None)
    env.pop("STD_CELL_LIBRARY", None)
    env.pop("PAD_CELL_LIBRARY", None)
    result = subprocess.run(["tclsh", str(source)], env=env, check=True,
                            text=True, capture_output=True)
    metadata = {}
    for line in result.stdout.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            metadata.setdefault(key, []).append(value)
    return metadata


def mapped_cells(path, library, liberty, excluded):
    # Repertorio inicial: netlist Verilog estructural emitida por Yosys.
    # No sirve como analizador general de Verilog ni sustituye link_design.
    text = path.read_text()
    if not re.search(r"^\s*module\s+counter\b", text, re.M):
        raise ValueError("Se requiere netlist del contador")
    cells = set(re.findall(r"^\s*(" + re.escape(library) + r"__\w+)\s+\S+\s*\(", text, re.M))
    if not cells or cells - liberty:
        raise ValueError(f"Celdas mapeadas inexistentes o no identificadas: {sorted(cells-liberty)}")
    if cells & excluded:
        raise ValueError(f"Celdas excluidas de síntesis: {sorted(cells & excluded)}")
    print(f"Netlist: {len(cells)} tipos de celdas del PDK; lista de exclusión comprobada.")


def inspect(metadata, netlist=None):
    def get(key):
        return metadata[key][0]

    lef = {}
    gds = set()
    for path in metadata["lef_file"]:
        for name, pins in lef_macros(Path(path)).items():
            if name in lef:
                raise ValueError(f"Macro LEF repetida: {name}")
            lef[name] = pins
    for path in metadata["gds_file"]:
        gds.update(gds_names(Path(path)))
    liberty = set(re.findall(r'\bcell\s*\(\s*"?([^"\s)]+)', Path(get("liberty")).read_text()))
    cdl = {
        m[1]: set(m[2].split())
        for m in re.finditer(r"^\.subckt\s+(\S+)\s+(.*)$",
                             Path(get("cdl")).read_text(), re.I | re.M)
    }
    verilog = set(re.findall(r"^\s*module\s+([\w$]+)\b", Path(get("verilog")).read_text(), re.M))
    views = {"LEF": set(lef), "GDS": gds, "CDL": set(cdl), "Verilog": verilog}
    print(f"{get('variant')} / {get('library')} / {get('corner')}")
    print("Liberty:", len(liberty), "; ".join(f"{name}: {len(cells)}" for name, cells in views.items()))
    if not liberty:
        raise ValueError("Liberty sin celdas")
    for name, cells in views.items():
        missing = liberty - cells
        if missing:
            raise ValueError(f"Celdas Liberty ausentes en {name}: {sorted(missing)}")
    for name in sorted(lef.keys() & cdl.keys()):
        if lef[name] != cdl[name]:
            print(f"PENDIENTE LEF/CDL {name}: sólo LEF={sorted(lef[name]-cdl[name])}; "
                  f"sólo CDL={sorted(cdl[name]-lef[name])}")
    print("Cobertura de nombres Liberty completa; geometría, pines especiales y LVS no certificados.")
    if netlist is not None:
        exclusion = Path(get("SYNTH_EXCLUDED_CELL_FILE"))
        if not exclusion.is_file():
            raise ValueError("Falta lista de exclusión del PDK")
        excluded = {line.split("#", 1)[0].strip() for line in exclusion.read_text().splitlines()}
        mapped_cells(netlist, get("library"), liberty, excluded)
    for key in ("FP_WELLTAP_CELL", "FP_ENDCAP_CELL", "CTS_ROOT_BUFFER", "CTS_CLK_BUFFERS",
                "FILL_CELLS", "SYNTH_EXCLUDED_CELL_FILE", "PNR_EXCLUDED_CELL_FILE"):
        if key in metadata:
            value = get(key)
            if key.endswith("_FILE") and not Path(value).is_file():
                print(f"PENDIENTE {key}: no existe en el PDK")
            else:
                print(f"{key}={value}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("family", choices=("gf180", "sky130"))
    parser.add_argument("payload", type=Path)
    parser.add_argument("--netlist", type=Path)
    args = parser.parse_args()
    try:
        inspect(read_config(args.family, args.payload.resolve(strict=True)), args.netlist)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f"[audit] {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
