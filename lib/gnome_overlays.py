"""Independent desktop settings layered over the pinned B3 profiles."""

import base64
import hashlib
import os
from pathlib import Path
import shlex
import stat
import tempfile
import time
from uuid import uuid4

from gi.repository import Gio, GLib

from gnome_desktop import (
    PROFILE, SCHEMAS, command, load_values, profile, publish, read_backup,
    restore_values, setting, snapshot, target, user_value, verify,
)
from gnome_tiling import accelerator, keybindings, FORGE_KEYS


BINDINGS = "org.gnome.desktop.wm.keybindings"
SHELL_KEYS = "org.gnome.shell.keybindings"
DOCK = "org.gnome.shell.extensions.dash-to-dock"
MEDIA = "org.gnome.settings-daemon.plugins.media-keys"
CUSTOM = MEDIA + ".custom-keybinding"
CUSTOM_ROOT = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/"
OPENBAR = "openbar@neuromorph"
SPACE_BAR = "space-bar@luchrioh"
ACTIVATION = "org.gnome.shell"
SCOPES = ("dock", "keybindings")
KITTY_INCLUDE = b"include ~/.local/share/guts-desktop/gks/kitty.conf"


def state_dir():
    return Path(GLib.get_user_state_dir()) / "guts-desktop" / "gnome"


def active_path(scope):
    return state_dir() / f"{scope}-active.json"


def effective(entries):
    """The base profiles still own everything except explicitly layered settings."""
    entries = dict(entries)
    for scope in SCOPES:
        active = active_path(scope)
        if active.exists():
            for row in read_backup(active)["changes"]:
                key = row["schema"], row["key"]
                if key in entries:
                    entries[key] = row["after"]
    return entries


def digest(data):
    return hashlib.sha256(data).hexdigest()


def extension_root():
    return Path(GLib.get_user_data_dir()).resolve() / "gnome-shell" / "extensions"


def base_fingerprint(directory, observed):
    """Accept exactly the reversible overlays recorded over a pinned extension."""
    observed = dict(observed)
    for scope in SCOPES:
        active = active_path(scope)
        if not active.exists():
            continue
        for row in read_backup(active)["files"]:
            path = Path(row["path"])
            if row["type"] != "file" or not path.is_relative_to(directory):
                continue
            name = path.relative_to(directory).as_posix()
            if observed.get(name) == row["after"]:
                if row["before"] is None:
                    observed.pop(name)
                else:
                    observed[name] = digest(base64.b64decode(row["before"]))
    return [[name, checksum] for name, checksum in sorted(observed.items(), key=lambda item: Path(item[0]).parts)]


def replace_file(path, data, mode):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        temporary = Path(stream.name)
        try:
            os.fchmod(stream.fileno(), mode)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def from_profile(scope, source):
    values = profile(PROFILE / scope, source)
    if scope == "dock":
        return values

    def set_keys(schema, key, keys, retain=False):
        settings, _, _ = setting(schema, key, source)
        original = settings.get_strv(key) if retain else []
        values[schema, key] = GLib.Variant("as", list(dict.fromkeys(original + keys))).print_(True)

    for number in range(1, 5):
        set_keys(BINDINGS, f"switch-to-workspace-{number}", [f"<Super>{number}"], retain=True)
        set_keys(BINDINGS, f"move-to-workspace-{number}", [f"<Super><Shift>{number}"], retain=True)
        # Keep application slots available through Ubuntu Dock after assigning the bare digits.
        set_keys(SHELL_KEYS, f"switch-to-application-{number}", [])
        set_keys(DOCK, f"app-hotkey-{number}", [f"<Super><Alt>{number}"])
        set_keys(DOCK, f"app-shift-hotkey-{number}", [f"<Super><Alt><Shift>{number}"])
    set_keys(BINDINGS, "switch-to-workspace-left", ["<Super>comma"], retain=True)
    set_keys(BINDINGS, "switch-to-workspace-right", ["<Super>period"], retain=True)
    # Retain one implementation of each app shortcut formerly registered by Shell and Dock.
    for number in range(1, 10):
        set_keys(SHELL_KEYS, f"open-new-window-application-{number}", [])
        if number > 4:
            set_keys(SHELL_KEYS, f"switch-to-application-{number}", [])

    targets = {
        "guts-kitty": ("Kitty", shlex.join([str(Path.home() / ".local/bin/kitty"), "--detach"]), "<Super>t"),
        "gks-kitty-window": ("Nueva ventana Kitty", shlex.join([str(Path.home() / ".local/bin/kitty"), "--detach"]), "<Super>Return"),
        "gks-zen": ("Zen Browser", "gtk-launch guts-zen", "<Super>b"),
        "gks-chatgpt": ("ChatGPT", "gtk-launch chatgpt", "<Super>c"),
    }
    media = Gio.Settings.new(MEDIA)
    paths = media.get_strv("custom-keybindings")
    for name, (label, executable, shortcut) in targets.items():
        path = f"{CUSTOM_ROOT}{name}/"
        schema = f"{CUSTOM}:{path}"
        if path not in paths:
            paths.append(path)
            values[schema, "name"] = GLib.Variant("s", label).print_(True)
            values[schema, "command"] = GLib.Variant("s", executable).print_(True)
        values[schema, "binding"] = GLib.Variant("s", shortcut).print_(True)
    values[MEDIA, "custom-keybindings"] = GLib.Variant("as", paths).print_(True)
    return values


def audit(values, source):
    """Compare newly claimed keys with the projected effective GNOME bindings."""
    by_key = {}
    schemas = (BINDINGS, SHELL_KEYS, "org.gnome.mutter.keybindings", "org.gnome.mutter.wayland.keybindings",
               DOCK, MEDIA, FORGE_KEYS)
    for schema in schemas:
        if schema == FORGE_KEYS:
            forge = Gio.Settings.new_full(source.lookup(schema, True), None, None)
            known = [(value, f"{schema} {key}") for key in forge.props.settings_schema.list_keys()
                     if forge.get_value(key).get_type_string() == "as" for value in forge.get_strv(key)]
        else:
            known = list(keybindings(schema, ("app-", "shortcut") if schema == DOCK else None))
            # Defaults from gnome_tiling's audit are included for missing keys only when effective.
            known = [(value, owner) for value, owner in known
                     if (owner.startswith("/") or value in Gio.Settings.new(schema).get_strv(owner.split()[-1]))]
        for value, owner in known:
            key = (schema, owner.split()[-1]) if not owner.startswith("/") else (f"{CUSTOM}:{owner}", "binding")
            if key not in values and value:
                by_key.setdefault(accelerator(value), set()).add(owner)

    for (schema, key), raw in values.items():
        if key == "custom-keybindings" or (schema.startswith(CUSTOM + ":") and key != "binding"):
            continue
        spec = setting(schema, key, source)[1]
        variant = GLib.Variant.parse(spec.get_value_type(), raw, None, None).unpack()
        for value in variant if isinstance(variant, list) else [variant]:
            if not value:
                continue
            normalized = accelerator(value)
            owners = by_key.setdefault(normalized, set())
            if owners:
                raise ValueError(f"Atajo en conflicto: {value} ({', '.join(sorted(owners))}).")
            owners.add(f"{schema} {key}")


def file_plan(scope):
    root = extension_root()
    if scope == "dock":
        return [(root / OPENBAR / "stylesheet.css", (PROFILE / "dock/stylesheet.css").read_bytes(), "file")]
    space = root / SPACE_BAR / "services/KeyBindings.js"
    original = space.read_bytes()
    reset = b'''                else {
                    this._desktopKeybindings.reset(name);
                }
'''
    if original.count(reset) != 1:
        raise ValueError("El código de Space Bar no coincide con la versión 34 esperada.")
    repo = PROFILE.parent.parent
    app = Path.home() / ".local/share/guts-desktop/gks"
    config = Path(GLib.get_user_config_dir())
    code = config / "Code/User/keybindings.json"
    plans = [
        (space, original.replace(reset, b""), "file"),
        (app / "kitty.conf", str(repo / "config/kitty/keybindings.gks.conf"), "link"),
        (code, str(repo / "config/vscode/keybindings.json"), "link"),
    ]
    kitty_dir = Path(os.environ.get("KITTY_CONFIG_DIRECTORY", config / "kitty"))
    kitty = kitty_dir / "kitty.conf"
    if kitty.exists():
        kitty = kitty.resolve()
        content = kitty.read_bytes()
        if KITTY_INCLUDE not in content.splitlines():
            plans.append((kitty, content.rstrip(b"\n") + b"\n\n" + KITTY_INCLUDE + b"\n", "file"))
    else:
        plans.append((kitty, KITTY_INCLUDE + b"\n", "file"))
    return plans


def file_state(path, kind):
    if not os.path.lexists(path):
        return None
    if kind == "link" and path.is_symlink():
        return os.readlink(path)
    if kind == "file" and path.is_file() and not path.is_symlink():
        return digest(path.read_bytes())
    raise ValueError(f"Destino con tipo inesperado: {path}.")


def file_backups(plans):
    rows = []
    for path, data, kind in plans:
        existing = file_state(path, kind)
        if existing is not None and (kind == "link" or path.name == "stylesheet.css"):
            raise ValueError(f"Se conserva un archivo previo en {path}.")
        before = base64.b64encode(path.read_bytes()).decode() if existing is not None else None
        after = digest(data) if kind == "file" else data
        mode = stat.S_IMODE(path.stat().st_mode) if existing is not None else 0o644
        rows.append({"path": str(path), "type": kind, "before": before,
                     "original": existing, "after": after, "mode": mode})
    return rows


def retired_app_link(row):
    path = Path.home() / ".local/share/guts-desktop/gks/tmux.conf"
    old_source = PROFILE.parent.parent / "config/tmux/keybindings.gks.conf"
    return (row["path"] == str(path) and row["type"] == "link" and row["before"] is None
            and row["original"] is None and row["after"] == str(old_source))


def check_files(rows, restoring=False):
    for row in rows:
        path = Path(row["path"])
        current = file_state(path, row["type"])
        if retired_app_link(row) and current in (None, row["after"]):
            continue
        if current == row["after"] and (row["type"] != "link" or path.is_file()):
            continue
        if restoring and current == row["original"]:
            continue
        raise ValueError(f"El archivo cambió desde la aplicación: {path}.")


def reload_openbar():
    # Mutate only the temporary disable list and keep its prior explicit value.
    from gnome_extensions import shell
    settings = Gio.Settings.new(ACTIVATION)
    original = settings.get_strv("disabled-extensions")
    raw = user_value(settings, "disabled-extensions")
    path = "/org/gnome/shell/disabled-extensions"
    if OPENBAR in original:
        raise ValueError("Open Bar debe estar activo.")
    command("dconf", "write", path, GLib.Variant("as", original + [OPENBAR]).print_(True))
    try:
        wait_openbar(shell, active=False)
    finally:
        if raw is None:
            command("dconf", "reset", path)
        else:
            command("dconf", "write", path, raw)
    wait_openbar(shell, active=True)


def wait_openbar(shell, active):
    for _ in range(50):
        state = shell("ListExtensions", output="(a{sa{sv}})").get(OPENBAR, {}).get("state")
        if (active and state == 1) or (not active and state in (2, 6)):
            return
        time.sleep(0.1)
    raise ValueError("Open Bar no terminó de recargar la hoja de estilos.")


def source_for(scope):
    if scope == "dock":
        return SCHEMAS
    from gnome_extensions import schema_source
    directory = state_dir() / "tiling-active"
    return schema_source(directory, ["forge@jmmaranan.com"])


def dependencies(scope):
    from gnome_extensions import manifest, verify_installed
    name = "panel" if scope == "dock" else "tiling"
    if not verify_installed(state_dir() / f"{name}-active", extension_root(), manifest(name),
                            PROFILE / "extensions" / name) == 0:
        raise ValueError(f"El perfil {name} debe estar activo.")
    if scope == "keybindings":
        if verify_installed(state_dir() / "extensions-active", extension_root(), manifest("extensions"),
                            PROFILE / "extensions/settings") != 0:
            raise ValueError("Space Bar y Vitals deben estar activos.")


def apply_scope(scope, path, source):
    dependencies(scope)
    values = from_profile(scope, source)
    if scope == "keybindings":
        audit(values, source)
    plans = file_plan(scope)
    files = file_backups(plans)
    rows = snapshot(values, source)
    publish(path, {"version": 1, "id": uuid4().hex, "target": target(), "changes": rows, "files": files})
    for (destination, data, kind), row in zip(plans, files):
        destination.parent.mkdir(parents=True, exist_ok=True)
        if kind == "file":
            replace_file(destination, data, row["mode"])
        else:
            destination.symlink_to(data)
    load_values(((row, row["after"]) for row in rows), source)
    if scope == "dock":
        reload_openbar()
    if not verify(values, source):
        raise ValueError(f"Verificación incompleta. Ejecuta revert {scope}.")
    print(f"{scope} aplicado. Respaldo: {path}")


def revert_scope(scope, path, source):
    backup = read_backup(path)
    check_files(backup["files"], restoring=True)
    # Restore dconf first so a conflict leaves all profile files in place.
    restore_values(backup["changes"], path, source)
    for row in backup["files"]:
        destination = Path(row["path"])
        if file_state(destination, row["type"]) == row["original"]:
            continue
        if row["before"] is None:
            destination.unlink()
        else:
            replace_file(destination, base64.b64decode(row["before"]), row["mode"])
    if scope == "dock":
        reload_openbar()
    path.rename(path.with_name(f"{scope}-{backup['id']}.restored.json"))
    print(f"{scope} revertido.")


def dispatch(scope, action):
    from gnome_extensions import session_requirements
    session_requirements()
    path = active_path(scope)
    if not path.exists() and action == "revert":
        print(f"{scope}: sin respaldo activo.")
        return 0
    source = source_for(scope)
    if not path.exists() and action == "apply":
        apply_scope(scope, path, source)
        return 0
    if action == "revert":
        revert_scope(scope, path, source)
        return 0
    backup = read_backup(path)
    check_files(backup["files"])
    values = from_profile(scope, source)
    recorded = {(row["schema"], row["key"]): row["after"] for row in backup["changes"]}
    if scope == "keybindings":
        audit(recorded | values, source)
    if not verify(recorded, source) or not verify(values, source):
        return 1
    if action == "apply" and scope == "keybindings":
        for row in backup["files"]:
            if retired_app_link(row):
                path = Path(row["path"])
                if file_state(path, "link") is not None:
                    if (path.parent.resolve() != path.parent or path.lstat().st_uid != os.geteuid()
                            or file_state(path, "link") != row["after"]):
                        raise ValueError(f"No se puede demostrar la propiedad del enlace histórico: {path}.")
                    path.unlink()
                    print(f"Enlace histórico retirado: {path}.")
    print(f"{scope} verificado.")
    return 0
