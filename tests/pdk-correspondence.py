#!/usr/bin/env python3
"""Comparación de archivos registrados, diagnóstico, no certificado de signoff."""
import argparse
import gzip
import re
from pathlib import Path


def cells(text):
    return set(re.findall(r'\bcell\s*\(\s*"?([^"\s)]+)', text))


def macros(path):
    text = path.read_text()
    return {
        match[1]: set(re.findall(r'^\s*PIN\s+(\S+)', match[2], re.M))
        for match in re.finditer(r'^MACRO\s+(\S+)\s*\n(.*?)^END\s+\1\b', text, re.M | re.S)
    }


def routing_thickness(path):
    return {
        match[1]: float(thickness[1])
        for match in re.finditer(r'^LAYER\s+(\S+)\s*\n(.*?)^END\s+\1\b', path.read_text(), re.M | re.S)
        if (thickness := re.search(r'\bTHICKNESS\s+(\S+)', match[2]))
    }


def compare_lib(upstream, ciel, label):
    a = gzip.decompress(upstream.read_bytes()) if upstream.suffix == ".gz" else upstream.read_bytes()
    b = ciel.read_bytes()
    x, y = cells(a.decode()), cells(b.decode())
    print(f"{label}: celdas ORFS={len(x)}, Ciel={len(y)}, diferencia={len(x ^ y)}, bytes iguales={a == b}")
    return a == b and x == y and bool(x)


def compare_macros(upstream, ciel, label):
    x = macros(upstream)
    y = {}
    for path in ciel:
        y.update(macros(path))
    different_pins = [name for name in x.keys() & y.keys() if x[name] != y[name]]
    print(f"{label}: macros ORFS={len(x)}, Ciel={len(y)}, diferencia={len(x.keys() ^ y.keys())}, pines distintos={len(different_pins)}")
    return x == y and bool(x)


def compare_gds(ciel, orfs_files, label):
    import klayout.db as k
    a, b = k.Layout(), k.Layout()
    a.read(str(ciel))
    for path in orfs_files:
        b.read(str(path))
    ac = {c.name: c for c in a.each_cell()}
    bc = {c.name: c for c in b.each_cell()}
    la = {(i.layer, i.datatype): a.layer(i) for i in a.layer_infos()}
    lb = {(i.layer, i.datatype): b.layer(i) for i in b.layer_infos()}
    common = set(ac) & set(bc)
    if abs(a.dbu - b.dbu) > 1e-10:
        print(f"{label}: DBU incompatibles")
        return False
    mismatches = 0
    for name in common:
        for layer in set(la) | set(lb):
            x = k.Region(ac[name].begin_shapes_rec(la[layer])) if layer in la else k.Region()
            y = k.Region(bc[name].begin_shapes_rec(lb[layer])) if layer in lb else k.Region()
            if not (x ^ y).is_empty():
                mismatches += 1
                break
    print(f"{label}: GDS celdas comunes={len(common)}, poligonos distintos={mismatches}, capas distintas={sorted(set(la)^set(lb))}")
    return bool(common) and set(ac) == set(bc) and la.keys() == lb.keys() and not mismatches


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--orfs", type=Path, required=True)
    parser.add_argument("--gf180", type=Path, required=True)
    parser.add_argument("--sky130", type=Path, required=True)
    parser.add_argument("--gds", action="store_true", help="comparar poligonos con KLayout Python fijado")
    args = parser.parse_args()
    gf = args.orfs / "flow/platforms/gf180"
    sky = args.orfs / "flow/platforms/sky130hd"
    glib = "gf180mcu_fd_sc_mcu9t5v0"
    slib = "sky130_fd_sc_hd"
    gf_tech = routing_thickness(gf / "lef/gf180mcu_5LM_1TM_9K_9t_tech.lef")
    results = []
    for variant in ("gf180mcuC", "gf180mcuD"):
        root = args.gf180 / variant / "libs.ref" / glib
        thickness = routing_thickness(root / "techlef" / f"{glib}__nom.tlef")
        print(f"{variant}: Metal5 ORFS={gf_tech.get('Metal5')}, Ciel={thickness.get('Metal5')}, routing igual={gf_tech == thickness}")
        geometry = gf_tech == thickness and bool(gf_tech)
        pins = compare_macros(gf / "lef/gf180mcu_5LM_1TM_9K_9t_sc.lef",
                              [root / "lef" / f"{glib}.lef"], variant)
        same_libs = []
        for corner in ("tt_025C_5v00", "ff_n40C_5v50", "ss_125C_4v50"):
            name = f"{glib}__{corner}.lib"
            same_libs.append(compare_lib(gf / "lib" / (name + ".gz"), root / "lib" / name, variant + " " + corner))
        if variant == "gf180mcuC":
            results.extend([geometry, pins, *same_libs])
    root = args.sky130 / "sky130A/libs.ref" / slib
    a = routing_thickness(sky / "lef/sky130_fd_sc_hd.tlef")
    b = routing_thickness(root / "techlef" / f"{slib}__nom.tlef")
    print(f"sky130A: espesores routing iguales={a == b}")
    results.append(a == b and bool(a))
    results.append(compare_macros(sky / "lef/sky130_fd_sc_hd_merged.lef",
                                  [root / "lef/sky130_fd_sc_hd.lef", root / "lef/sky130_ef_sc_hd.lef"], "sky130A"))
    name = f"{slib}__tt_025C_1v80.lib"
    results.append(compare_lib(sky / "lib" / name, root / "lib" / name, "sky130A TT"))
    if args.gds:
        gf_gds = args.gf180 / "gf180mcuC/libs.ref" / glib / "gds" / f"{glib}.gds"
        results.append(compare_gds(gf_gds, sorted((gf / "gds/9t").glob("*.gds")), "gf180mcuC"))
        results.append(compare_gds(root / "gds" / f"{slib}.gds",
                                   [sky / "gds/sky130_fd_sc_hd.gds"], "sky130A"))
    print("Comparacion estricta:", "COINCIDE" if all(results) else "DIFERENCIAS; no mezclar plataformas")
    # Incluso si coincidiera, las pruebas GDS/DRC/LVS/STA son independientes.
    return 0 if all(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
