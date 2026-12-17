"""Instalación de los ZIP fijados y ciclo de vida de las extensiones de Desktop."""

import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import tempfile
import time
import tomllib
from uuid import uuid4
from zipfile import ZipFile

from gi.repository import Gio, GLib

from gnome_overlays import active_path, base_fingerprint, effective
from gnome_tiling import ASSISTANT, VOLATILE, audit_shortcuts, config_dir, seed_config, verify_config

from gnome_desktop import (
    PROFILE, SCHEMAS, command, load_values, profile, publish, read_backup,
    restore_values, setting, snapshot, target, user_value, verify,
)


EXTENSIONS = PROFILE / "extensions"
SHELL = "org.gnome.Shell"
INTERFACE = SHELL + ".Extensions"
SHELL_PATH = "/org/gnome/Shell"
SETTINGS = "org.gnome.shell"
ACTIVE = 1
RUNNING = {ACTIVE, 7, 8}
# Caché y estado de diagnóstico que Space Bar escribe al generar su CSS.
GENERATED = {
    "extensions": {
        "org.gnome.shell.extensions.space-bar.appearance": ("application-styles", "custom-styles-failed"),
    },
    "tiling": {VOLATILE[0]: (VOLATILE[1], "window-overrides-reload-trigger")},
    "panel": {
        "org.gnome.shell.extensions.openbar": (
            "monitor-height", "monitor-width", "import-export", "pause-reload", "reloadstyle",
        ),
    },
}


def shell(method, signature=None, *args, interface=INTERFACE, output=None):
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    params = GLib.Variant(signature, args) if signature else None
    result = bus.call_sync(SHELL, SHELL_PATH, interface, method, params,
                           GLib.VariantType.new(output) if output else None,
                           Gio.DBusCallFlags.NO_AUTO_START, 5000, None)
    return result.unpack()[0]


def manifest(scope):
    with (EXTENSIONS / "manifest.toml").open("rb") as stream:
        records = tomllib.load(stream)["extension"]
    if not records:
        raise ValueError("Manifiesto de extensiones vacío.")
    uuids = set()
    for record in records:
        uuid = record["uuid"]
        if (not re.fullmatch(r"[a-zA-Z0-9.-]+@[a-zA-Z0-9.-]+", uuid) or uuid in uuids
                or not re.fullmatch(r"https://extensions\.gnome\.org/review/download/[0-9]+\.shell-extension\.zip",
                                    record["source"])
                or not re.fullmatch(r"[a-f0-9]{64}", record["sha256"])
                or "46" not in record["shell-versions"]):
            raise ValueError(f"Manifiesto inválido para {uuid}.")
        uuids.add(uuid)
    selected = [row for row in records if row.get("scope", "extensions") == scope]
    if not selected:
        raise ValueError(f"No hay extensiones registradas para {scope}.")
    return selected


def patches(records):
    files = {}
    for record in records:
        if "patch" not in record:
            continue
        name = record["patch"]
        if not re.fullmatch(r"[a-zA-Z0-9.-]+\.patch", name):
            raise ValueError(f"Nombre de parche inválido: {name}.")
        patch = EXTENSIONS / record["scope"] / name
        if hashlib.sha256(patch.read_bytes()).hexdigest() != record["patch-sha256"]:
            raise ValueError(f"SHA-256 incorrecto: {patch}.")
        files[record["uuid"]] = patch
    return files


def session_requirements():
    version = shell("Get", "(ss)", SHELL, "ShellVersion", interface="org.freedesktop.DBus.Properties")
    if version.split(".")[0] != "46" or os.environ.get("XDG_SESSION_TYPE") != "wayland":
        raise ValueError("Desktop requiere una sesión GNOME Shell 46 sobre Wayland.")
    settings = Gio.Settings.new(SETTINGS)
    if (settings.get_boolean("disable-extension-version-validation")
            or settings.get_boolean("disable-user-extensions")
            or not settings.get_boolean("allow-extension-installation")):
        raise ValueError("La sesión debe permitir extensiones de usuario y validar su versión.")


def protect_keybindings():
    wm = Gio.Settings.new("org.gnome.desktop.wm.keybindings")
    # Space Bar 34 restablece estos atajos al iniciar incluso con su opción apagada.
    custom = [f"move-to-workspace-{number}" for number in range(1, 11)
              if wm.get_user_value(f"move-to-workspace-{number}") is not None]
    if custom:
        raise ValueError("Space Bar 34 restablecería atajos personalizados: " + ", ".join(custom))


def fingerprint(directory):
    if directory.is_symlink() or not directory.is_dir():
        raise ValueError(f"Directorio de extensión incompatible: {directory}")
    files = []
    for path in sorted(directory.rglob("*")):
        mode = path.lstat().st_mode
        if stat.S_ISDIR(mode):
            continue
        if not stat.S_ISREG(mode):
            raise ValueError(f"Archivo de extensión incompatible: {path}")
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        files.append([path.relative_to(directory).as_posix(), digest])
    return files


def stage(record, destination, archive, patch=None):
    command("curl", "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
            "--proto-redir", "=https", "--max-time", "45", "--output", str(archive), record["source"])
    if hashlib.sha256(archive.read_bytes()).hexdigest() != record["sha256"]:
        raise ValueError(f"SHA-256 incorrecto: {record['uuid']}.")
    with ZipFile(archive) as bundle:
        names = set()
        for member in bundle.infolist():
            mode = stat.S_IFMT(member.external_attr >> 16)
            path = Path(member.filename)
            if (path.is_absolute() or ".." in path.parts or path in names
                    or mode not in (0, stat.S_IFDIR, stat.S_IFREG)):
                raise ValueError(f"Entrada no válida en el ZIP: {member.filename}")
            names.add(path)
        bundle.extractall(destination)
    metadata = json.loads((destination / "metadata.json").read_text())
    if (metadata["uuid"] != record["uuid"] or metadata["version"] != record["version"]
            or metadata["shell-version"] != record["shell-versions"]):
        raise ValueError(f"Metadatos incompatibles: {record['uuid']}.")
    if patch:
        command("patch", "--batch", "--forward", "--fuzz=0", "-p1",
                "--directory", str(destination), "--input", str(patch))
    command("glib-compile-schemas", "--strict", str(destination / "schemas"))
    return fingerprint(destination)


def schema_source(backup_dir, uuids):
    source = SCHEMAS
    for uuid in uuids:
        source = Gio.SettingsSchemaSource.new_from_directory(str(backup_dir / uuid), source, False)
    return source


def matches_files(root, receipts, allow_missing=False):
    for uuid, receipt in receipts.items():
        directory = root / uuid
        if allow_missing and not os.path.lexists(directory):
            continue
        if base_fingerprint(directory, fingerprint(directory)) != receipt:
            raise ValueError(f"Archivos modificados localmente: {directory}.")


def generated_values(source, scope):
    for schema, keys in GENERATED[scope].items():
        for key in keys:
            settings, _, _ = setting(schema, key, source)
            yield {"schema": schema, "key": key, "before": user_value(settings, key)}


def verify_installed(directory, root, records, profile_dir):
    backup = extension_backup(directory, root)
    receipts = backup["files"]
    if backup["packages"] != {row["uuid"]: row["sha256"] for row in records}:
        raise ValueError("El manifiesto cambió desde la instalación. Revierte antes de aplicar otra revisión.")
    patches(records)
    if backup.get("patches", {}) != {row["uuid"]: row["patch-sha256"] for row in records if "patch" in row}:
        raise ValueError("Los parches instalados difieren del manifiesto. Revierte antes de actualizar.")
    matches_files(root, receipts)
    source = schema_source(directory, receipts)
    entries = effective(profile(profile_dir, source))
    if profile_dir.name == "tiling":
        if not active_path("keybindings").exists():
            audit_shortcuts(entries, source)
        verify_config(root / records[0]["uuid"])
        entries.pop(VOLATILE)
        if ASSISTANT not in Gio.Settings.new(SETTINGS).get_strv("disabled-extensions"):
            raise ValueError("Ubuntu Tiling Assistant debe estar deshabilitado durante B4.1.")
    if not verify(entries, source):
        return 1
    enabled = Gio.Settings.new(SETTINGS).get_strv("enabled-extensions")
    disabled = Gio.Settings.new(SETTINGS).get_strv("disabled-extensions")
    extensions = shell("ListExtensions", output="(a{sa{sv}})")
    if profile_dir.name == "tiling" and extensions.get(ASSISTANT, {}).get("state") in RUNNING:
        raise ValueError("Ubuntu Tiling Assistant sigue ejecutándose.")
    pending = []
    for record in records:
        uuid = record["uuid"]
        if uuid not in enabled or uuid in disabled:
            print(f"{uuid}: deshabilitada en GSettings.")
            return 1
        if uuid not in extensions:
            pending.append(uuid)
            continue
        info = extensions[uuid]
        errors = shell("GetExtensionErrors", "(s)", uuid, output="(as)")
        if (info.get("state") != ACTIVE or info.get("path") != str(root / uuid)
                or info.get("version") != record["version"] or errors):
            print(f"{uuid}: estado {info.get('state')}, errores {errors or info.get('error') or 'ninguno'}.")
            return 1
        print(f"{uuid} v{record['version']}: activa, SHA-256 verificado y sin errores de extensión.")
    if pending:
        print("GNOME Shell aún no ha cargado: " + ", ".join(pending)
              + ". Verifica tras iniciar una nueva sesión gráfica.")
        return 2
    return 0


def extension_backup(directory, root):
    backup = read_backup(directory / "receipt.json")
    if backup["extension-root"] != str(root):
        raise ValueError("El respaldo de extensiones corresponde a otro XDG_DATA_HOME.")
    return backup


def apply_extensions(directory, root, records, scope, profile_dir):
    if scope == "extensions" and not directory.exists():
        protect_keybindings()
    if not verify(effective(profile())):
        raise ValueError("Se requiere que el perfil B3.1 esté aplicado.")
    if directory.exists():
        return verify_installed(directory, root, records, profile_dir)
    uuids = [record["uuid"] for record in records]
    settings = Gio.Settings.new(SETTINGS)
    enabled = settings.get_strv("enabled-extensions")
    disabled = settings.get_strv("disabled-extensions")
    registered = shell("ListExtensions", output="(a{sa{sv}})")
    for uuid in uuids:
        if (uuid in enabled or uuid in disabled or uuid in registered
                or os.path.lexists(root / uuid)
                or os.path.lexists(root.parent / "extension-updates" / uuid)):
            raise ValueError(f"Existe una instalación o preferencia previa de {uuid}.")
    if not settings.is_writable("enabled-extensions"):
        raise ValueError("La lista de extensiones habilitadas está bloqueada.")
    if scope == "tiling":
        if ASSISTANT not in registered or not settings.is_writable("disabled-extensions"):
            raise ValueError("Ubuntu Tiling Assistant debe estar disponible y poder deshabilitarse.")
        if os.path.lexists(config_dir()):
            raise ValueError(f"Existe un perfil Forge previo. Se conserva {config_dir()}.")
    patch_files = patches(records)
    root.mkdir(parents=True, exist_ok=True)
    with (tempfile.TemporaryDirectory(dir=root.parent) as staging,
          tempfile.TemporaryDirectory(dir=directory.parent) as transaction):
        staging, transaction = Path(staging), Path(transaction)
        receipts = {}
        for record in records:
            uuid = record["uuid"]
            staged = staging / uuid
            receipts[uuid] = stage(record, staged, staging / f"{uuid}.zip", patch_files.get(uuid))
            shutil.copytree(staged / "schemas", transaction / uuid)
        source = schema_source(transaction, uuids)
        entries = profile(profile_dir, source)
        if scope == "tiling":
            audit_shortcuts(entries, source)
        rows = snapshot(entries, source)
        backup = {"version": 1, "id": uuid4().hex, "target": target(), "extension-root": str(root),
                  "packages": {row["uuid"]: row["sha256"] for row in records},
                  "patches": {row["uuid"]: row["patch-sha256"] for row in records if "patch" in row},
                  "files": receipts, "changes": rows, "generated": list(generated_values(source, scope)),
                  "activation": {key: {"user": user_value(settings, key), "effective": settings.get_strv(key)}
                                 for key in ("enabled-extensions", "disabled-extensions")}}
        if scope == "tiling":
            backup["assistant-active"] = registered[ASSISTANT]["state"] == ACTIVE
        publish(transaction / "receipt.json", backup)
        transaction.rename(directory)
        if scope == "tiling":
            seed_config(staging / uuids[0])
        for uuid in uuids:
            (staging / uuid).rename(root / uuid)
    load_values(((row, row["after"]) for row in rows), source)
    # Lee la lista de nuevo para conservar las entradas ajenas añadidas durante la descarga.
    activation = settings.get_strv("enabled-extensions")
    states = {"enabled-extensions": activation + uuids}
    if scope == "tiling":
        inactive = settings.get_strv("disabled-extensions")
        if ASSISTANT not in inactive:
            states["disabled-extensions"] = [*inactive, ASSISTANT]
    load_values(({"schema": SETTINGS, "key": key}, GLib.Variant("as", values).print_(True))
                for key, values in states.items())
    if scope == "tiling":
        wait_for_assistant(False)
    print(f"Extensiones instaladas en el perfil de usuario. Respaldo: {directory}")
    return verify_installed(directory, root, records, profile_dir)


def restore_activation(backup, uuids):
    settings = Gio.Settings.new(SETTINGS)
    for key, prior in backup["activation"].items():
        current = settings.get_strv(key)
        remaining = [uuid for uuid in current if uuid not in uuids]
        if current == remaining:
            continue
        path = "/org/gnome/shell/" + key
        if remaining == prior["effective"] and prior["user"] is None:
            command("dconf", "reset", path)
        else:
            value = prior["user"] if remaining == prior["effective"] else GLib.Variant("as", remaining).print_(True)
            command("dconf", "write", path, value)


def wait_for_assistant(active):
    for _ in range(40):
        info = shell("ListExtensions", output="(a{sa{sv}})").get(ASSISTANT, {})
        state = info.get("state")
        if (active and state == ACTIVE) or (not active and state not in RUNNING):
            return
        time.sleep(0.15)
    raise ValueError("Ubuntu Tiling Assistant no llegó al estado esperado.")


def restore_assistant(backup):
    prior = backup["activation"]["disabled-extensions"]
    settings = Gio.Settings.new(SETTINGS)
    current = settings.get_strv("disabled-extensions")
    wanted = ASSISTANT in prior["effective"]
    if wanted != (ASSISTANT in current):
        restored = [uuid for uuid in current if uuid != ASSISTANT]
        previous = [uuid for uuid in prior["effective"] if uuid != ASSISTANT]
        if restored == previous:
            restored = prior["effective"]
        elif wanted:
            restored.append(ASSISTANT)
        path = "/org/gnome/shell/disabled-extensions"
        if restored == prior["effective"] and prior["user"] is None:
            command("dconf", "reset", path)
        else:
            value = prior["user"] if restored == prior["effective"] else GLib.Variant("as", restored).print_(True)
            command("dconf", "write", path, value)
    wait_for_assistant(backup["assistant-active"])


def revert_extensions(directory, root, scope):
    if not directory.exists():
        print("No hay un respaldo activo de extensiones.")
        return 0
    backup = extension_backup(directory, root)
    receipts = backup["files"]
    matches_files(root, receipts, allow_missing=True)
    source = schema_source(directory, receipts)
    generated_keys = {(row["schema"], row["key"]) for row in backup["generated"]}
    changes = [row for row in backup["changes"] if (row["schema"], row["key"]) not in generated_keys]
    for row in changes:
        settings, _, path = setting(row["schema"], row["key"], source)
        if user_value(settings, row["key"]) not in (row["before"], row["after"]):
            raise ValueError(f"Cambio local en {path}{row['key']}. Respaldo conservado.")
    for uuid in receipts:
        if os.path.lexists(root.parent / "extension-updates" / uuid):
            raise ValueError(f"Existe una actualización pendiente de {uuid}.")
    restore_activation(backup, receipts)
    for _ in range(20):
        extensions = shell("ListExtensions", output="(a{sa{sv}})")
        if all(extensions.get(uuid, {}).get("state") not in RUNNING for uuid in receipts):
            break
        time.sleep(0.15)
    else:
        raise ValueError(f"GNOME Shell aún está desactivando extensiones. Repite revert {scope}.")
    generated = []
    for row in backup["generated"]:
        settings, _, _ = setting(row["schema"], row["key"], source)
        generated.append({**row, "after": user_value(settings, row["key"])})
    restore_values(changes + generated, directory, source)
    for uuid in receipts:
        path = root / uuid
        if os.path.lexists(path):
            if extensions.get(uuid, {}).get("path") == str(path):
                if not shell("UninstallExtension", "(s)", uuid, output="(b)"):
                    raise ValueError(f"GNOME Shell no pudo retirar {uuid}.")
            elif path.is_dir():
                shutil.rmtree(path)
            if os.path.lexists(path):
                raise ValueError(f"Quedaron archivos de {uuid}.")
    if scope == "tiling":
        if os.path.lexists(config_dir()):
            archived = directory / "forge-settings"
            if os.path.lexists(archived):
                raise ValueError(f"Ya existe un perfil Forge archivado en {archived}.")
            shutil.move(config_dir(), archived)
        restore_assistant(backup)
    restored = directory.with_name(f"{scope}-{backup['id']}.restored")
    directory.rename(restored)
    print(f"{scope}: perfil revertido. Respaldo archivado en {restored}.")
    return 0


def dispatch(action, state, scope):
    root = Path(GLib.get_user_data_dir()).resolve() / "gnome-shell" / "extensions"
    directory = state / f"{scope}-active"
    profile_dir = EXTENSIONS / ("settings" if scope == "extensions" else scope)
    if action != "revert":
        session_requirements()
        records = manifest(scope)
    if action == "verify":
        if not directory.exists():
            raise ValueError(f"{scope}: perfil sin instalar.")
        return verify_installed(directory, root, records, profile_dir)

    os.umask(0o077)
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (state / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if action == "apply":
            if scope == "panel":
                b32 = state / "extensions-active"
                if not b32.exists() or verify_installed(b32, root, manifest("extensions"), EXTENSIONS / "settings"):
                    raise ValueError("B3.3 requiere las extensiones de B3.2 activas.")
            if scope == "tiling":
                panel = state / "panel-active"
                if not panel.exists() or verify_installed(panel, root, manifest("panel"), EXTENSIONS / "panel"):
                    raise ValueError("B4.1 requiere el panel B3.3 activo.")
            return apply_extensions(directory, root, records, scope, profile_dir)
        return revert_extensions(directory, root, scope)
