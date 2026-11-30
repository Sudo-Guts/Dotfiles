#!/usr/bin/env python3
"""Extractor acotado para artefactos fijados. No ejecuta contenido del archivo."""
import shutil
import stat
import subprocess
import tempfile
import struct
import sys
import tarfile
import zipfile
from pathlib import Path, PurePosixPath

MAX_ENTRIES = 20000
MAX_BYTES = 4 * 1024**3
HARD_MAX_ENTRIES = 100000
HARD_MAX_BYTES = 16 * 1024**3


def parts(name):
    if name.startswith("/") or "\\" in name or any(ord(c) < 32 or ord(c) == 127 for c in name):
        raise ValueError("Ruta de archivo incompatible")
    chunks = PurePosixPath(name).parts
    if ".." in chunks:
        raise ValueError("Ruta ascendente no admitida")
    return chunks


def validate_links(items):
    # Incluye los directorios implícitos; no consulta el filesystem anfitrión.
    kinds = {chunk: item[1] for chunk, item in items.items()}
    kinds[()] = "dir"
    for chunk in items:
        for n in range(1, len(chunk)):
            parent = chunk[:n]
            if kinds.setdefault(parent, "dir") != "dir":
                raise ValueError("Padre no es un directorio")

    for chunk, (_, kind, _, link) in items.items():
        if kind != "link":
            continue
        # Resolver en orden POSIX, sin normalizar antes de seguir enlaces.
        if not link or link.startswith("/") or "\\" in link or any(
            ord(c) < 32 or ord(c) == 127 for c in link
        ):
            raise ValueError("Enlace incompatible")
        pending = link.split("/")
        current = list(chunk[:-1])
        followed = 1
        while pending:
            component = pending.pop(0)
            if kinds.get(tuple(current)) != "dir":
                raise ValueError("Componente intermedio no es un directorio")
            if component in ("", "."):
                continue
            if component == "..":
                if not current:
                    raise ValueError("Enlace fuera de la raiz")
                current.pop()
                continue
            current.append(component)
            target = tuple(current)
            if target not in kinds:
                raise ValueError("Enlace sin destino interno")
            if kinds[target] == "link":
                followed += 1
                if followed > 40:
                    raise ValueError("Cadena de enlaces demasiado larga o ciclica")
                current.pop()
                target_link = items[target][3]
                if not target_link or target_link.startswith("/") or "\\" in target_link or any(
                    ord(c) < 32 or ord(c) == 127 for c in target_link
                ):
                    raise ValueError("Enlace incompatible")
                pending = target_link.split("/") + pending


def extract(archive, destination, fmt, root, max_entries=MAX_ENTRIES, max_bytes=MAX_BYTES, policy="-"):
    max_entries, max_bytes = int(max_entries), int(max_bytes)
    if not 0 < max_entries <= HARD_MAX_ENTRIES or not 0 < max_bytes <= HARD_MAX_BYTES:
        raise ValueError("Limites de extraccion invalidos")
    if policy not in ("-", "vscode"):
        raise ValueError("Politica de extraccion desconocida")
    dst = Path(destination)
    if not dst.is_dir() or dst.is_symlink() or any(dst.iterdir()):
        raise ValueError("La extraccion requiere un directorio privado vacio")
    with (tarfile.open(archive, "r:*") if fmt == "tar" else zipfile.ZipFile(archive)) as source:
        records = source if fmt == "tar" else source.infolist()
        items = {}
        total = 0
        for count, record in enumerate(records, 1):
            if count > max_entries:
                raise ValueError("Demasiados objetos en el archivo")
            if fmt == "tar":
                name, size, mode = record.name, record.size, record.mode
                kind = "dir" if record.isdir() else "file" if record.isfile() else "link" if record.issym() else "special"
                link = record.linkname if kind == "link" else ""
            else:
                name, size, mode = record.filename, record.file_size, record.external_attr >> 16
                file_type = stat.S_IFMT(mode)
                kind = "dir" if record.is_dir() and file_type in (0, stat.S_IFDIR) else "file" if not record.is_dir() and file_type in (0, stat.S_IFREG) else "special"
                link = ""
            chunk = parts(name)
            if root != "-":
                if not chunk or chunk[0] != root:
                    raise ValueError("Raiz inesperada en el archivo")
                chunk = chunk[1:]
            if not chunk and kind == "dir":
                continue
            # Microsoft distribuye chrome-sandbox como setuid. La copia
            # gestionada es de usuario y nunca conserva ese bit ni setgid.
            if (policy == "vscode" and fmt == "tar" and root in ("VSCode-linux-x64", "VSCode-linux-arm64")
                    and chunk == ("chrome-sandbox",) and kind == "file" and mode & 0o6000 == 0o4000):
                mode &= ~0o4000
            if not chunk or chunk in items or kind == "special" or mode & 0o6000 or size < 0:
                raise ValueError("Objeto duplicado, especial o privilegiado en el archivo")
            total += size
            if total > max_bytes:
                raise ValueError("Tamaño descomprimido excede el limite")
            items[chunk] = (record, kind, mode, link)

        validate_links(items)
        for chunk, (record, kind, mode, _) in items.items():
            path = dst.joinpath(*chunk)
            if kind == "dir":
                path.mkdir(parents=True, exist_ok=True)
            elif kind == "file":
                path.parent.mkdir(parents=True, exist_ok=True)
                with (source.extractfile(record) if fmt == "tar" else source.open(record)) as src, path.open("xb") as out:
                    shutil.copyfileobj(src, out)
                path.chmod(0o755 if mode & 0o111 else 0o644)
        for chunk, (_, kind, _, link) in items.items():
            if kind == "link":
                path = dst.joinpath(*chunk)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.symlink_to(link)


def extract_pdk(destination, module, max_entries, max_bytes, *archives):
    """Union privada de activos Ciel verificados, regulares y sin solapamiento."""
    max_entries, max_bytes = int(max_entries), int(max_bytes)
    roots = {
        "pdk-gf180": {"gf180mcuA", "gf180mcuB", "gf180mcuC", "gf180mcuD"},
        "pdk-sky130": {"sky130A", "sky130B"},
    }[module]
    if not (0 < max_entries <= HARD_MAX_ENTRIES and 0 < max_bytes <= HARD_MAX_BYTES):
        raise ValueError("Limites PDK invalidos")
    dst = Path(destination)
    if not dst.is_dir() or dst.is_symlink() or any(dst.iterdir()) or not 1 <= len(archives) <= 8:
        raise ValueError("Destino PDK incompatible")
    count = total = 0
    for archive in archives:
        with tempfile.TemporaryDirectory(prefix=".pdk-", dir=dst.parent) as temporary:
            work = Path(temporary)
            raw = work / "part.tar"
            # Acotar tambien la representacion tar (cabeceras y padding).
            limit = max_bytes + max_entries * 4096 + 1024**2
            with raw.open("xb") as output:
                proc = subprocess.Popen(["zstd", "-dc", "--", archive], stdout=subprocess.PIPE)
                try:
                    length = 0
                    while block := proc.stdout.read(1024 * 1024):
                        length += len(block)
                        if length > limit:
                            raise ValueError("Flujo zstd excede el limite PDK")
                        output.write(block)
                    if proc.wait() != 0:
                        raise ValueError("Flujo zstd invalido")
                finally:
                    if proc.poll() is None:
                        proc.kill()
                    proc.stdout.close()
                    proc.wait()
            part = work / "part"
            part.mkdir()
            extract(raw, part, "tar", "-", max_entries, max_bytes)
            for path in sorted(part.rglob("*")):
                relative = path.relative_to(part)
                if relative.parts[0] not in roots or path.is_symlink():
                    raise ValueError("Objeto PDK fuera de variantes aprobadas")
                target = dst / relative
                if path.is_dir():
                    if target.exists() and not target.is_dir():
                        raise ValueError("Conflicto de directorio PDK")
                    target.mkdir(parents=True, exist_ok=True)
                    continue
                if not path.is_file() or target.exists() or target.is_symlink():
                    raise ValueError("Archivo PDK duplicado o incompatible")
                count += 1
                total += path.stat().st_size
                if count > max_entries or total > max_bytes:
                    raise ValueError("Union PDK excede limites")
                target.parent.mkdir(parents=True, exist_ok=True)
                path.rename(target)
    if {p.name for p in dst.iterdir()} != roots:
        raise ValueError("Variantes PDK incompletas")

def elf(path, arch):
    with open(path, "rb") as file:
        data = file.read(20)
    machine = {"x86_64": 62, "aarch64": 183}[arch]
    if len(data) != 20 or data[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", data, 18)[0] != machine:
        raise ValueError("Ejecutable ELF de arquitectura incompatible")


def desktop(out, binary, icon, app="kitty"):
    name, comment, category = {
        "kitty": ("Kitty", "Terminal GUTS", "System;TerminalEmulator;"),
        "vscode": ("Visual Studio Code", "Editor", "Development;IDE;"),
        "zen": ("Zen Browser", "Navegador", "Network;WebBrowser;"),
    }[app]
    # Desktop Entry: una capa de escape para Exec y otra para la cadena.
    def value(text):
        return text.replace("\\", "\\\\")
    def quote(arg):
        return '"' + "".join("\\" + c if c in '\\"$`' else c for c in arg.replace("%", "%%")) + '"'
    if not all(p.startswith("/") and not any(ord(c) < 32 or ord(c) == 127 for c in p) for p in (binary, icon)):
        raise ValueError("Ruta de lanzador incompatible")
    Path(out).write_text(
        f"[Desktop Entry]\nName={name}\nComment={comment}\n"
        f"Exec={value(quote(binary))}\nIcon={value(icon)}\n"
        f"Type=Application\nCategories={category}\nTerminal=false\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    try:
        command, *args = sys.argv[1:]
        if command == "extract" and len(args) in (4, 6, 7) and args[2] in ("tar", "zip"):
            extract(*args)
        elif command == "extract-pdk" and len(args) >= 5:
            extract_pdk(*args)
        elif command == "elf" and len(args) == 2:
            elf(*args)
        elif command == "desktop" and len(args) in (3, 4):
            desktop(*args)
        else:
            raise ValueError("Uso invalido de archive.py")
    except (ValueError, OSError, KeyError, tarfile.TarError, zipfile.BadZipFile) as exc:
        print(f"[error] {exc}", file=sys.stderr)
        sys.exit(1)
