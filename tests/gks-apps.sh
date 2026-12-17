#!/usr/bin/env bash
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
kitty="$(command -v kitty)"
nvim="$(command -v nvim)"
tmux="$(command -v tmux)"
export GKS_NVIM_PLUGINS="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy"
cleanup() {
    "$tmux" -S "$work/tmux.sock" kill-server 2>/dev/null || true
    rm -rf -- "$work"
}
trap cleanup EXIT
export HOME="$work"
export XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" XDG_STATE_HOME="$work/state"
mkdir -p "$HOME/.local/share/guts-desktop/gks" "$XDG_CONFIG_HOME/tmux"
ln -s "$repo/config/kitty/keybindings.gks.conf" "$HOME/.local/share/guts-desktop/gks/kitty.conf"
ln -s "$repo/config/tmux/keybindings.gks.conf" "$HOME/.local/share/guts-desktop/gks/tmux.conf"
ln -s "$repo/config/tmux/tmux.conf" "$XDG_CONFIG_HOME/tmux/tmux.conf"

"$kitty" +runpy '
from kitty.config import load_config
from sys import argv

bad = []
options = load_config(argv[1], accumulate_bad_lines=bad)
assert not bad, bad
definitions = {
    key.definition
    for keys in options.keyboard_modes[""].keymap.values()
    for key in keys
}
expected = {
    "close_window_with_confirmation ignore-shell",
    "show_scrollback",
    "goto_tab 9",
    "neighboring_window left",
    "move_window right",
    "launch --cwd=current --location=vsplit",
    "launch --cwd=current --location=hsplit",
    "start_resizing_window",
    "copy_to_clipboard",
    "paste_from_clipboard",
}
assert expected <= definitions, expected - definitions
print("Kitty: configuración efectiva, cierre confirmado, scrollback y selector de pestañas.")
' "$repo/config/kitty/kitty.conf"

"$tmux" -S "$work/tmux.sock" -f "$repo/config/tmux/tmux.conf" new-session -d -s gks sh
"$tmux" -S "$work/tmux.sock" list-keys > "$work/tmux.log"
rg -q 'prefix +(DC|Delete) +.*confirm-before.*kill-pane' "$work/tmux.log"
rg -q 'prefix +f +.*search-backward-incremental' "$work/tmux.log"
rg -q 'prefix +R +.*rename-window' "$work/tmux.log"
rg -q 'prefix +C-r +.*source-file' "$work/tmux.log"
python3 - "$work/tmux.sock" "$tmux" <<'PY'
import os
import subprocess
import sys
import time
import pty
import select

socket, tmux = sys.argv[1:]
base = [tmux, "-S", socket]

def get(*args):
    return subprocess.check_output(base + list(args), text=True).strip()

def expect(predicate):
    for _ in range(40):
        if predicate():
            return
        time.sleep(.05)
    raise AssertionError(get("list-panes", "-F", "#{pane_id} #{pane_left} #{pane_width} #{pane_active}"))

pid, master = pty.fork()
if pid == 0:
    os.environ["TERM"] = "xterm"
    os.execv(tmux, base + ["attach-session", "-t", "gks"])

def key(value):
    os.write(master, value)
    time.sleep(.15)

def panes():
    return get("list-panes", "-F", "#{pane_id} #{pane_left} #{pane_width} #{pane_active}").splitlines()

try:
    expect(lambda: bool(get("list-clients")))
    key(b"\x02x")
    expect(lambda: len(panes()) == 2 and panes()[1].split()[1] != "0")
    original = panes()[0].split()[0]
    key(b"\x02h")
    expect(lambda: panes()[0].endswith(" 1"))
    key(b"\x02L")
    expect(lambda: panes()[0].split()[0] != original)
    old_width = panes()[0].split()[2]
    key(b"\x02r")
    expect(lambda: get("list-clients", "-F", "#{client_key_table}") == "guts-resize")
    key(b"l")
    expect(lambda: panes()[0].split()[2] != old_width)
    key(b"\x1b")
    expect(lambda: get("list-clients", "-F", "#{client_key_table}") == "root")
    key(b"\x02\x1b[3~")
    screen = bytearray()
    for _ in range(10):
        if select.select([master], [], [], .15)[0]:
            screen.extend(os.read(master, 8192))
        if b"Cerrar panel" in screen:
            break
    assert b"Cerrar panel" in screen, screen[-500:]
    key(b"n")
    expect(lambda: len(panes()) == 2)
finally:
    os.close(master)
print("Tmux: división, foco, intercambio, redimensionamiento y cancelación de cierre en un cliente real.")
PY

"$nvim" --headless -u NONE -i NONE "+set runtimepath^=$repo/config/nvim" \
    '+lua vim.g.mapleader = " "; require("config.nvim.keymaps")' \
    '+lua local ok, err = pcall(dofile, "'"$repo"'/tests/gks-nvim.lua"); if not ok then print(err); vim.cmd.cquit() end' '+qa!'
python3 - "$repo" <<'PY'
import json
from pathlib import Path
import sys
repo = Path(sys.argv[1])
data = json.loads((repo / "config/vscode/keybindings.json").read_text())
bundle = Path("/usr/share/code/resources/app/out/vs/workbench/workbench.desktop.main.js").read_text()
assert len({row["key"] for row in data}) == len(data)
for row in data:
    assert row["command"] in bundle, row
print("VS Code: comandos de los grupos y editores presentes en el producto instalado.")
PY
