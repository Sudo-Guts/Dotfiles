#!/usr/bin/env python3
"""Interfaz pequeña para RTL, formal, síntesis y GLS. Sin shell ni PATH global EDA."""
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ASIC = Path(__file__).resolve().parent
PROJECT = ASIC.parent
PHYSICAL = {"floorplan", "placement", "cts", "routing", "sta", "drc", "lvs", "gdsii"}
LOGICAL = {"lint", "sim", "fpv", "synth", "lec", "gls"}
TECH = {
    "gf180": ("gf180mcuC", "gf180mcu_fd_sc_mcu9t5v0", "tt_025C_5v00"),
    "sky130": ("sky130A", "sky130_fd_sc_hd", "tt_025C_1v80"),
}


def identifier(value):
    if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", value):
        raise ValueError(f"Identificador HDL incompatible: {value}")
    return value


def local_file(value, suffixes=None):
    path = Path(value)
    if path.is_absolute():
        raise ValueError(f"Se requiere ruta relativa a ASIC/: {value}")
    resolved = (ASIC / path).resolve(strict=True)
    if not resolved.is_relative_to(PROJECT) or not resolved.is_file():
        raise ValueError(f"Archivo fuera del proyecto o no regular: {value}")
    if suffixes and resolved.suffix.lower() not in suffixes:
        raise ValueError(f"Tipo de fuente no soportado: {value}")
    return resolved


def rtl_sources():
    config = local_file(os.environ.get("RTL_FILES", "rtl_files.txt"))
    sources = [
        local_file(line.strip(), {".v", ".sv"})
        for line in config.read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]
    if not sources or len(sources) != len(set(sources)):
        raise ValueError("Lista RTL vacía o con rutas duplicadas")
    return sources


def quote_yosys(path):
    value = str(path)
    if any(c in value for c in ('"', '\\', '\n', '\r', ';')):
        raise ValueError(f"Ruta incompatible con sintaxis Yosys: {path}")
    return '"' + value + '"'


def eda(*args, cwd=None, capture=False):
    command = [os.environ.get("DOTFILES", "dotfiles"), "eda", *map(str, args)]
    result = subprocess.run(command, cwd=cwd, check=True, text=True,
                            stdout=subprocess.PIPE if capture else None)
    return result.stdout.strip() if capture else None


def build_dir(technology, target):
    root = ASIC / "build"
    base = root / technology
    for path in (root, base):
        if path.is_symlink() or (path.exists() and not path.is_dir()):
            raise ValueError(f"Destino de build incompatible: {path}")
        path.mkdir(exist_ok=True)
    # No se sobrescribe ni se borra una ejecución anterior.
    return Path(tempfile.mkdtemp(prefix=target + "-", dir=base))


def library_path(technology, variant, library):
    payload = Path(eda("pdk", technology, capture=True)).resolve(strict=True)
    root = payload / variant / "libs.ref" / library
    if not root.is_dir():
        raise ValueError("No se encuentra la biblioteca de la variante seleccionada")
    return root


def synth(work, sources, top, base, library, corner):
    liberty = base / "lib" / f"{library}__{corner}.lib"
    if not liberty.is_file():
        raise ValueError("Liberty de la esquina seleccionada ausente")
    read = "read_verilog -sv " + " ".join(map(quote_yosys, sources))
    script = (
        f"read_liberty -lib {quote_yosys(liberty)}; {read}; synth -top {top}; "
        "write_verilog -noattr generic.v; "
        f"dfflibmap -liberty {quote_yosys(liberty)}; abc -liberty {quote_yosys(liberty)}; "
        "clean; check -assert; write_verilog -noattr mapped.v"
    )
    (work / "synthesis.ys").write_text(script + "\n", encoding="utf-8")
    eda("yosys", "-Q", "-s", "synthesis.ys", cwd=work)
    if not (work / "mapped.v").is_file() or f"{library}__" not in (work / "mapped.v").read_text():
        raise ValueError("No se obtuvo netlist mapeada a la biblioteca solicitada")


def main():
    if len(sys.argv) != 2:
        raise ValueError("Usa make <objetivo>")
    target = sys.argv[1]
    if target == "help":
        print("GUTS ASIC: make lint sim fpv synth lec gls")
        print("TECHNOLOGY=gf180 (predeterminado) o sky130. Resultados en build/<tecnología>/.")
        print("Bloqueados hasta aprobación física: " + " ".join(sorted(PHYSICAL)))
        return
    if target in PHYSICAL:
        raise ValueError(f"{target}: gate OpenROAD/ORFS/PDK/signoff pendiente; no se generó salida")
    if target not in LOGICAL:
        raise ValueError(f"Objetivo desconocido: {target}")
    tech = os.environ.get("TECHNOLOGY", "gf180")
    if tech not in TECH:
        raise ValueError("Tecnología no aprobada")
    selection = tuple(os.environ.get(key, default) for key, default in
                      zip(("PDK_VARIANT", "CELL_LIBRARY", "CORNER"), TECH[tech]))
    if selection != TECH[tech]:
        raise ValueError("Combinación variante/biblioteca/esquina no aprobada")
    variant, library, corner = selection
    top = identifier(os.environ.get("TOP", "counter"))
    sources = rtl_sources()
    if target in {"sim", "gls"}:
        tb = local_file(os.environ.get("SIM_TB", "../SIM/tb.v"), {".v", ".sv"})
        tb_top = identifier(os.environ.get("TB_TOP", "tb"))
    if target == "fpv":
        formal = local_file(os.environ.get("FPV_CONFIG", "formal/fpv/counter.sby"), {".sby"})
    base = library_path(tech, variant, library) if target in {"synth", "lec", "gls"} else None
    work = build_dir(tech, target)
    print(f"Salida de {target}: {work}", flush=True)
    if target == "lint":
        eda("verilator", "--lint-only", "--top-module", top, *sources, cwd=work)
    elif target == "sim":
        eda("iverilog", "-g2012", "-s", tb_top, "-o", "rtl.vvp", *sources, tb, cwd=work)
        eda("vvp", "rtl.vvp", cwd=work)
    elif target == "fpv":
        eda("sby", "-d", work.relative_to(ASIC) / "proof", formal, cwd=ASIC)
    else:
        synth(work, sources, top, base, library, corner)
        if target == "lec":
            read = "read_verilog -sv " + " ".join(map(quote_yosys, sources))
            config = f"[gold]\n{read}\nprep -top {top}\n\n[gate]\nread_verilog generic.v\nprep -top {top}\n\n[strategy basic]\nuse sat\ndepth 12\n"
            (work / "equivalence.eqy").write_text(config, encoding="utf-8")
            eda("eqy", "-d", "proof", "equivalence.eqy", cwd=work)
        elif target == "gls":
            eda("iverilog", "-g2012", "-DFUNCTIONAL", "-DUNIT_DELAY=#0", "-s", tb_top,
                "-o", "gate.vvp", base / "verilog/primitives.v",
                base / "verilog" / f"{library}.v", "mapped.v", tb, cwd=work)
            eda("vvp", "gate.vvp", cwd=work)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        print(f"[ASIC] {error}", file=sys.stderr)
        sys.exit(1)
