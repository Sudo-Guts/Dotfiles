#!/usr/bin/env bash
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
kitty="$(command -v kitty)"
nvim="$(command -v nvim)"
export GKS_NVIM_PLUGINS="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy"
cleanup() {
    rm -rf -- "$work"
}
trap cleanup EXIT
export HOME="$work"
export XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" XDG_STATE_HOME="$work/state"
mkdir -p "$HOME/.local/share/guts-desktop/gks"
ln -s "$repo/config/kitty/keybindings.gks.conf" "$HOME/.local/share/guts-desktop/gks/kitty.conf"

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
