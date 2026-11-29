#!/usr/bin/env python3
"""Extractor acotado para artefactos fijados. No ejecuta contenido del archivo."""
import posixpath
import shutil
import stat
import struct
import sys
import tarfile
import zipfile
from pathlib import Path, PurePosixPath

MAX_ENTRIES = 20000
MAX_BYTES = 4 * 1024**3


def parts(name):
    if name.startswith("/") or "\\" in name or any(ord(c) < 32 or ord(c) == 127 for c in name):
        raise ValueError("Ruta de archivo incompatible")
    chunks = PurePosixPath(name).parts
    if ".." in chunks:
        raise ValueError("Ruta ascendente no admitida")
    return chunks


def extract(archive, destination, fmt, root):
    dst = Path(destination)
    if not dst.is_dir() or dst.is_symlink() or any(dst.iterdir()):
        raise ValueError("La extraccion requiere un directorio privado vacio")
    with (tarfile.open(archive, "r:*") if fmt == "tar" else zipfile.ZipFile(archive)) as source:
        records = source.getmembers() if fmt == "tar" else source.infolist()
        if len(records) > MAX_ENTRIES:
            raise ValueError("Demasiados objetos en el archivo")
        items = {}
        total = 0
        for record in records:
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
            if not chunk or chunk in items or kind == "special" or mode & 0o6000 or size < 0:
                raise ValueError("Objeto duplicado, especial o privilegiado en el archivo")
            total += size
            if total > MAX_BYTES:
                raise ValueError("Tamaño descomprimido excede el limite")
            items[chunk] = (record, kind, mode, link)

        # No se extrae sobre enlaces ni se permiten enlaces hacia objetos ajenos.
        for chunk, (_, kind, _, link) in items.items():
            for n in range(1, len(chunk)):
                if chunk[:n] in items and items[chunk[:n]][1] != "dir":
                    raise ValueError("Padre no es un directorio")
            if kind == "link":
                if not link or link.startswith("/") or "\\" in link or any(ord(c) < 32 or ord(c) == 127 for c in link):
                    raise ValueError("Enlace incompatible")
                target = posixpath.normpath(posixpath.join(*chunk[:-1], link) if chunk[:-1] else link)
                target_parts = parts(target)
                if target_parts not in items or items[target_parts][1] not in ("file", "dir"):
                    raise ValueError("Enlace sin destino interno regular")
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


def elf(path, arch):
    with open(path, "rb") as file:
        data = file.read(20)
    machine = {"x86_64": 62, "aarch64": 183}[arch]
    if len(data) != 20 or data[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", data, 18)[0] != machine:
        raise ValueError("Ejecutable ELF de arquitectura incompatible")


def desktop(out, binary, icon):
    # Desktop Entry: una capa de escape para Exec y otra para la cadena.
    def value(text):
        return text.replace("\\", "\\\\")
    def quote(arg):
        return '"' + "".join("\\" + c if c in '\\"$`' else c for c in arg.replace("%", "%%")) + '"'
    if not all(p.startswith("/") and not any(ord(c) < 32 or ord(c) == 127 for c in p) for p in (binary, icon)):
        raise ValueError("Ruta de lanzador incompatible")
    Path(out).write_text(
        "[Desktop Entry]\nName=Kitty\nComment=Terminal GUTS\n"
        f"Exec={value(quote(binary))}\nIcon={value(icon)}\n"
        "Type=Application\nCategories=System;TerminalEmulator;\nTerminal=false\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    try:
        command, *args = sys.argv[1:]
        if command == "extract" and len(args) == 4 and args[2] in ("tar", "zip"):
            extract(*args)
        elif command == "elf" and len(args) == 2:
            elf(*args)
        elif command == "desktop" and len(args) == 3:
            desktop(*args)
        else:
            raise ValueError("Uso invalido de archive.py")
    except (ValueError, OSError, KeyError, tarfile.TarError, zipfile.BadZipFile) as exc:
        print(f"[error] {exc}", file=sys.stderr)
        sys.exit(1)
