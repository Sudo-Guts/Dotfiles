#!/usr/bin/env python3
"""Interfaz pequeña para RTL, formal, síntesis y GLS. Sin shell ni PATH global EDA."""
import json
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
ALIASES = {"place": "placement", "route": "routing", "gds": "gdsii"}
CHECK_GOALS = ("lint", "sim", "fpv")
RECEIPT = ".guts-run.json"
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


def build_base(technology, create=False):
    root = ASIC / "build"
    base = root / technology
    for path in (root, base):
        if path.is_symlink() or (path.exists() and not path.is_dir()):
            raise ValueError(f"Destino de build incompatible: {path}")
        if create:
            path.mkdir(exist_ok=True)
    return base


def build_dir(technology, target):
    # No se sobrescribe ni se borra una ejecución anterior.
    work = Path(tempfile.mkdtemp(prefix=target + "-", dir=build_base(technology, create=True)))
    (work / RECEIPT).write_text(json.dumps({"schema": 1, "technology": technology,
                                           "goal": target, "run": work.name}) + "\n")
    return work


def managed_run(technology, name):
    if not re.fullmatch(r"(?:lint|sim|fpv|synth|lec|gls|check)-[a-z0-9_]{8}", name):
        raise ValueError("RUN debe identificar una ejecución GUTS, no una ruta")
    work = build_base(technology) / name
    receipt = work / RECEIPT
    if work.is_symlink() or not work.is_dir() or receipt.is_symlink() or not receipt.is_file():
        raise ValueError("Ejecución no administrada")
    expected = {"schema": 1, "technology": technology, "goal": name.split("-")[0], "run": name}
    if json.loads(receipt.read_text()) != expected:
        raise ValueError("Recibo de ejecución incompatible")
    return work


def archive_run(technology):
    # clean conserva el resultado y sólo mueve una ejecución explícita.
    work = managed_run(technology, os.environ.get("RUN", ""))
    archive = ASIC / "build" / "archive"
    for path in (archive, archive / technology):
        if path.is_symlink() or (path.exists() and not path.is_dir()):
            raise ValueError("Destino de archivo incompatible")
        path.mkdir(exist_ok=True)
    # Reserva exclusiva del destino, sin reemplazar un archivo anterior.
    destination = archive / technology / work.name
    destination.mkdir()
    try:
        work.rename(destination / "run")
    except OSError:
        destination.rmdir()
        raise
    print(f"Resultado conservado en {destination / 'run'}")


def view_run(technology):
    work = managed_run(technology, os.environ.get("RUN", ""))
    value = os.environ.get("VIEW", "")
    if not value:
        raise ValueError("Selecciona VIEW relativo a RUN (por ejemplo counter.vcd)")
    path = Path(value)
    if path.is_absolute():
        raise ValueError("VIEW debe ser relativo a RUN")
    view = (work / path).resolve(strict=True)
    if not view.is_relative_to(work) or not view.is_file():
        raise ValueError("VIEW fuera de la ejecución o no regular")
    tool = {".gds": "klayout", ".oas": "klayout", ".vcd": "gtkwave",
            ".fst": "gtkwave"}.get(view.suffix.lower())
    if tool is None:
        raise ValueError("Formato de visualización no soportado")
    eda(tool, view, cwd=work)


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


def equivalence(work, sources, top, liberty, mapped=False):
    read = "read_verilog -sv " + " ".join(map(quote_yosys, sources))
    # No se permiten celdas sin modelo funcional. Las omitidas por el
    # importador de Liberty provocan fallo de jerarquía si se instancian.
    if mapped:
        gate = (f"read_liberty -ignore_miss_func -ignore_miss_dir -ignore_miss_data_latch "
                f"{quote_yosys(liberty)}\nread_verilog mapped.v\n"
                f"hierarchy -simcheck -top {top}\n")
        kind = "mapped"
    else:
        gate = f"read_verilog generic.v\nhierarchy -simcheck -top {top}\n"
        kind = "generic"
    config = (f"[gold]\n{read}\nhierarchy -simcheck -top {top}\nprep -top {top}\ncheck -assert\n"
              f"\n[gate]\n{gate}prep -flatten -top {top}\ncheck -assert\n"
              "\n[strategy basic]\nuse sat\ndepth 12\n")
    name = f"equivalence-{kind}.eqy"
    (work / name).write_text(config, encoding="utf-8")
    eda("eqy", "-d", f"proof-{kind}", name, cwd=work)


def run_goal(target):
    if target == "help":
        print("GUTS ASIC: make check | lint sim fpv synth lec gls | all")
        print("Visualizar: make gui RUN=<ejecución> VIEW=counter.vcd; archivar: make clean RUN=<ejecución>")
        print("TECHNOLOGY=gf180 (predeterminado) o sky130. Resultados en build/<tecnología>/.")
        print("Bloqueados hasta aprobación física: " + " ".join(sorted(PHYSICAL)))
        return
    target = ALIASES.get(target, target)
    if target in PHYSICAL or target == "all":
        raise ValueError(f"{target}: gate OpenROAD/Open PDKs/signoff pendiente; no se generó salida")
    if target not in LOGICAL | {"check", "gui", "clean"}:
        raise ValueError(f"Objetivo desconocido: {target}")
    tech = os.environ.get("TECHNOLOGY", "gf180")
    if tech not in TECH:
        raise ValueError("Tecnología no aprobada")
    selection = tuple(os.environ.get(key, default) for key, default in
                      zip(("PDK_VARIANT", "CELL_LIBRARY", "CORNER"), TECH[tech]))
    if selection != TECH[tech]:
        raise ValueError("Combinación variante/biblioteca/esquina no aprobada")
    variant, library, corner = selection
    if target == "clean":
        archive_run(tech)
        return
    if target == "gui":
        view_run(tech)
        return
    top = identifier(os.environ.get("TOP", "counter"))
    sources = rtl_sources()
    if target in {"sim", "gls", "check"}:
        tb = local_file(os.environ.get("SIM_TB", "../SIM/tb.v"), {".v", ".sv"})
        tb_top = identifier(os.environ.get("TB_TOP", "tb"))
    if target == "fpv":
        formal = local_file(os.environ.get("FPV_CONFIG", "formal/fpv/counter.sby"), {".sby"})
    base = library_path(tech, variant, library) if target in {"synth", "lec", "gls", "check"} else None
    if target == "check":
        # El control lógico no declara signoff. Reutiliza una sola netlist
        # mapeada para las dos pruebas de equivalencia y GLS.
        local_file(os.environ.get("FPV_CONFIG", "formal/fpv/counter.sby"), {".sby"})
        for goal in CHECK_GOALS:
            run_goal(goal)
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
        if target in {"lec", "check"}:
            liberty = base / "lib" / f"{library}__{corner}.lib"
            equivalence(work, sources, top, liberty)
            equivalence(work, sources, top, liberty, mapped=True)
        if target in {"gls", "check"}:
            eda("iverilog", "-g2012", "-DFUNCTIONAL", "-DUNIT_DELAY=#0", "-s", tb_top,
                "-o", "gate.vvp", base / "verilog/primitives.v",
                base / "verilog" / f"{library}.v", "mapped.v", tb, cwd=work)
            eda("vvp", "gate.vvp", cwd=work)


if __name__ == "__main__":
    try:
        if len(sys.argv) != 2:
            raise ValueError("Usa make <objetivo>")
        run_goal(sys.argv[1])
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        print(f"[ASIC] {error}", file=sys.stderr)
        sys.exit(1)
