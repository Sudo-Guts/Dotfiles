"""Aplica el perfil GNOME sin usar el estado ni los instaladores de Core."""

import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import tomllib
from uuid import uuid4

from gi.repository import Gio, GLib


PROFILE = Path(__file__).resolve().parent.parent / "config" / "gnome"
SCHEMAS = Gio.SettingsSchemaSource.get_default()


def command(*args, data=None):
    result = subprocess.run(args, input=data, capture_output=True, text=True, check=True)
    return result.stdout.strip()


def setting(schema_id, key, source=SCHEMAS):
    name, separator, custom_path = schema_id.partition(":")
    schema = source.lookup(name, True)
    if schema is None or not schema.has_key(key):
        raise LookupError(f"{schema_id} {key}")
    path = schema.get_path()
    if separator:
        if path or not re.fullmatch(r"/(?:[a-zA-Z0-9_-]+/)+", custom_path):
            raise ValueError(f"Ruta de GSettings inválida: {schema_id}")
        path = custom_path
    if path is None:
        raise LookupError(f"{schema_id} {key}")
    return Gio.Settings.new_full(schema, None, custom_path if separator else None), schema.get_key(key), path


def variant(spec, value):
    parsed = GLib.Variant.parse(spec.get_value_type(), value, None, None)
    if not spec.range_check(parsed):
        raise ValueError(f"Valor fuera del rango de {spec.get_name()}: {value}")
    return parsed


def profile(directory=PROFILE, schema_source=SCHEMAS):
    entries = {}
    for module in sorted(directory.glob("*.toml")):
        with module.open("rb") as source:
            schemas = tomllib.load(source)
        module_entries = {}
        try:
            for schema_id, keys in schemas.items():
                for key, value in keys.items():
                    _, spec, _ = setting(schema_id, key, schema_source)
                    module_entries[schema_id, key] = variant(spec, value).print_(True)
        except LookupError as error:
            if module.stem != "tiling":
                raise
            print(f"Se omiten los márgenes de tiling. Esquema o clave ausente: {error}")
        else:
            if entries.keys() & module_entries.keys():
                raise ValueError(f"Claves repetidas en {module.name}")
            entries.update(module_entries)
    if not entries:
        raise ValueError(f"Perfil vacío: {directory}")
    return entries


def verify(entries, schema_source=SCHEMAS):
    matches = True
    for (schema_id, key), expected in entries.items():
        settings, _, _ = setting(schema_id, key, schema_source)
        actual = settings.get_value(key).print_(True)
        if actual != expected:
            print(f"{schema_id} {key}: {actual} (esperado {expected})")
            matches = False
    return matches


def user_value(settings, key):
    value = settings.get_user_value(key)
    return None if value is None else value.print_(True)


def load_values(entries, schema_source=SCHEMAS):
    groups = {}
    for row, value in entries:
        _, _, path = setting(row["schema"], row["key"], schema_source)
        groups.setdefault(path.strip("/"), []).append(f'{row["key"]}={value}\n')
    if groups:
        data = "\n".join(f"[{group}]\n{''.join(lines)}" for group, lines in groups.items())
        command("dconf", "load", "/", data=data)


def publish(active, backup):
    with tempfile.NamedTemporaryFile(mode="w", dir=active.parent, delete=False) as stream:
        temporary = Path(stream.name)
        try:
            json.dump(backup, stream, ensure_ascii=False, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
            temporary.replace(active)
        finally:
            temporary.unlink(missing_ok=True)
    directory = os.open(active.parent, os.O_DIRECTORY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)


def target():
    return {
        "config": str(Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config").resolve()),
        "profile": os.environ.get("DCONF_PROFILE") or "user",
    }


def read_backup(active):
    backup = json.loads(active.read_text())
    if (backup["version"] != 1 or backup["target"] != target()
            or not re.fullmatch(r"[0-9a-f]{32}", backup["id"])):
        raise ValueError(f"El respaldo no corresponde al perfil dconf actual: {active}")
    return backup


def snapshot(entries, schema_source=SCHEMAS):
    rows = []
    for (schema_id, key), after in entries.items():
        settings, _, _ = setting(schema_id, key, schema_source)
        if settings.get_value(key).print_(True) == after:
            continue
        if not settings.is_writable(key):
            raise ValueError(f"Clave bloqueada: {schema_id} {key}")
        rows.append({"schema": schema_id, "key": key, "before": user_value(settings, key), "after": after})
    return rows


def apply(active, entries):
    if active.exists():
        read_backup(active)
        if not verify(entries):
            raise ValueError(f"Ya existe un respaldo activo en {active}. Revierte antes de volver a aplicar.")
        print(f"Perfil ya aplicado. Respaldo activo: {active}")
        return
    rows = snapshot(entries)
    if not rows:
        print("El perfil ya coincide con los valores actuales.")
        return
    publish(active, {"version": 1, "id": uuid4().hex, "target": target(), "changes": rows})
    print(f"Respaldo previo: {active}", flush=True)
    load_values((row, row["after"]) for row in rows)
    if not verify(entries):
        raise ValueError("La verificación falló. Ejecuta revert para recuperar los valores anteriores.")
    print(f"Perfil aplicado y verificado ({len(rows)} claves modificadas).")


def restore_values(rows, active, schema_source=SCHEMAS):
    resets = []
    writes = []
    for row in rows:
        key = row["key"]
        settings, spec, path = setting(row["schema"], key, schema_source)
        current = user_value(settings, key)
        if current == row["before"]:
            continue
        if current != row["after"] or not settings.is_writable(key):
            raise ValueError(f"Cambio local o clave bloqueada en {path}{key}. Respaldo conservado: {active}")
        if row["before"] is None:
            resets.append(path + key)
        else:
            writes.append((row, variant(spec, row["before"]).print_(True)))
    load_values(writes, schema_source)
    for key_path in resets:
        command("dconf", "reset", key_path)
    for row in rows:
        settings, _, _ = setting(row["schema"], row["key"], schema_source)
        if user_value(settings, row["key"]) != row["before"]:
            raise ValueError(f"Reversión incompleta. Respaldo conservado: {active}")


def revert(active):
    if not active.exists():
        print("No hay un respaldo activo que revertir.")
        return
    backup = read_backup(active)
    restore_values(backup["changes"], active)
    restored = active.with_name(f'{backup["id"]}.restored.json')
    active.rename(restored)
    print(f"Valores anteriores restaurados. Respaldo archivado: {restored}")


def main():
    parser = argparse.ArgumentParser(description="Perfil GUTS Desktop para GNOME 46")
    parser.add_argument("action", choices=("apply", "verify", "revert"))
    parser.add_argument("scope", nargs="?", choices=("extensions", "panel", "tiling", "dock", "keybindings"))
    args = parser.parse_args()
    action = args.action
    if os.geteuid() == 0:
        raise ValueError("Ejecuta dotfiles-desktop como usuario normal.")
    if action != "verify":
        command("bash", "-c",
                'source "$1/lib/common.sh"; dotfiles_platform_require_supported',
                "bash", str(PROFILE.parent.parent))
    if os.environ.get("GSETTINGS_BACKEND", "dconf") != "dconf":
        raise ValueError("Este perfil requiere el backend dconf.")
    if action != "revert":
        version = command("gnome-shell", "--version")
        if not re.fullmatch(r"GNOME Shell 46(?:\.[0-9]+)+", version):
            raise ValueError(f"Se requiere GNOME Shell 46. Versión detectada: {version}")

    state_home = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state")
    state = state_home / "guts-desktop" / "gnome"
    from gnome_overlays import SCOPES, active_path, dispatch as overlay_dispatch, effective

    if args.scope and args.scope not in SCOPES:
        from gnome_extensions import dispatch

        if action == "revert":
            dependency = {"extensions": "keybindings", "tiling": "keybindings", "panel": "dock"}.get(args.scope)
            if dependency and active_path(dependency).exists():
                raise ValueError(f"Revierte primero el perfil {dependency}.")
        return dispatch(action, state, args.scope)

    if action == "verify":
        if args.scope:
            return overlay_dispatch(args.scope, action)
        if verify(effective(profile())):
            print("Perfil GNOME 46 verificado.")
            return 0
        return 1

    os.umask(0o077)
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (state / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if args.scope:
            return overlay_dispatch(args.scope, action)
        active = state / "active.json"
        if action == "apply":
            apply(active, effective(profile()))
        else:
            if any(active_path(scope).exists() for scope in SCOPES):
                raise ValueError("Revierte los perfiles dock y keybindings antes del perfil base.")
            revert(active)
    return 0


def run():
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as error:
        sys.exit(f"Falló {error.cmd[0]}: {error.stderr.strip() or error.returncode}")
    except (GLib.Error, OSError, LookupError, ValueError) as error:
        sys.exit(str(error))
