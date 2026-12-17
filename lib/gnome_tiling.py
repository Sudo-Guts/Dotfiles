"""Atajos y archivos de perfil del tiling híbrido."""

import os
from pathlib import Path
import re
import shutil
import tempfile

from gi.repository import Gio, GLib

from gnome_desktop import SCHEMAS, setting, target, variant


ASSISTANT = "tiling-assistant@ubuntu.com"
FORGE_KEYS = "org.gnome.shell.extensions.forge.keybindings"
VOLATILE = ("org.gnome.shell.extensions.forge", "tiling-mode-enabled")


def accelerator(value):
    aliases = {"control": "ctrl", "primary": "ctrl", "mod1": "alt"}
    modifiers = re.findall(r"<([^>]+)>", value.lower())
    return (*sorted(aliases.get(mod, mod) for mod in modifiers), value.split(">")[-1].lower())


def keybindings(schema_id, prefix=None):
    schema = SCHEMAS.lookup(schema_id, True)
    if schema is None:
        return
    settings = Gio.Settings.new_full(schema, None, None)
    for key in schema.list_keys():
        if prefix and not key.startswith(prefix):
            continue
        if key != "custom-keybindings" and settings.get_value(key).get_type_string() == "as":
            for value in set(settings.get_strv(key) + settings.get_default_value(key).unpack()):
                if value:
                    yield value, f"{schema_id} {key}"
    if schema_id == "org.gnome.settings-daemon.plugins.media-keys":
        for path in settings.get_strv("custom-keybindings"):
            custom = Gio.Settings.new_with_path(schema_id + ".custom-keybinding", path)
            binding = custom.get_string("binding")
            if binding:
                yield binding, path


def audit_shortcuts(entries, source):
    occupied = {}
    for schema in ("org.gnome.desktop.wm.keybindings", "org.gnome.mutter.keybindings",
                   "org.gnome.mutter.wayland.keybindings", "org.gnome.shell.keybindings",
                   "org.gnome.settings-daemon.plugins.media-keys"):
        for binding, owner in keybindings(schema):
            occupied[accelerator(binding)] = owner
    for binding, owner in keybindings("org.gnome.shell.extensions.dash-to-dock", ("app-", "shortcut")):
        occupied[accelerator(binding)] = owner
    for (schema, key), raw in entries.items():
        if schema != FORGE_KEYS:
            continue
        _, spec, _ = setting(schema, key, source)
        for binding in variant(spec, raw).unpack():
            normalized = accelerator(binding)
            if normalized in occupied:
                raise ValueError(f"Atajo de Forge en conflicto: {binding} ({occupied[normalized]}).")
            occupied[normalized] = key


def config_dir():
    return Path(target()["config"]) / "forge"


def seed_config(package):
    destination = config_dir()
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as work:
        profile = Path(work) / "forge"
        stylesheet = profile / "stylesheet" / "forge"
        stylesheet.mkdir(parents=True)
        shutil.copyfile(package / "stylesheet.css", stylesheet / "stylesheet.css")
        shutil.copytree(package / "config", profile / "config")
        if os.path.lexists(destination):
            raise ValueError(f"Existe un perfil Forge previo: {destination}.")
        profile.rename(destination)


def verify_config(root):
    css = config_dir() / "stylesheet/forge/stylesheet.css"
    if not css.is_file() or css.read_bytes() != (root / "stylesheet.css").read_bytes():
        raise ValueError(f"El CSS de foco de Forge difiere del perfil: {css}.")
