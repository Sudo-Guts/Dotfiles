#!/usr/bin/env bash
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
cleanup() {
    local result=$?
    for ((attempt=0; attempt<10; attempt++)); do
        if rm -rf -- "$work" 2>/dev/null; then
            return "$result"
        fi
        sleep 0.2
    done
    rm -rf -- "$work"
    return "$result"
}
trap cleanup EXIT
mkdir -m 700 -- "$work"/{config,data,cache,runtime,state,Desktop}
printf 'user-db:user\n' > "$work/profile"
export HOME="$work"
export XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache"
export XDG_RUNTIME_DIR="$work/runtime" XDG_STATE_HOME="$work/state" DCONF_PROFILE="$work/profile"
export GSETTINGS_BACKEND=dconf XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
export GUTS_GKS_TEST_DIR="$work"
unset DISPLAY WAYLAND_DISPLAY
export GDK_BACKEND=wayland

dbus-run-session -- bash -Eeuo pipefail -s -- "$repo" <<'TEST'
repo="$1"
desktop="$repo/bin/dotfiles-desktop"
work="$GUTS_GKS_TEST_DIR"
state="$XDG_STATE_HOME/guts-desktop/gnome"
shell_pid=""
stop_shell() {
    if [[ -n "$shell_pid" ]]; then
        kill "$shell_pid" 2>/dev/null || true
        wait "$shell_pid" 2>/dev/null || true
        shell_pid=""
    fi
}
finish() {
    result=$?
    if (( result != 0 )); then
        tail -n 90 "$work/"*.shell.log >&2
    fi
    stop_shell
}
trap finish EXIT
start_shell() {
    local log="$1"
    shift
    gnome-shell --headless --wayland --virtual-monitor 1280x720 --sm-disable --no-x11 --mode=ubuntu \
        "$@" > "$work/$log.shell.log" 2>&1 &
    shell_pid=$!
    for ((attempt=0; attempt<60; attempt++)); do
        if gdbus call --session --timeout 1 --dest org.gnome.Shell --object-path /org/gnome/Shell \
            --method org.freedesktop.DBus.Properties.Get org.gnome.Shell ShellVersion >/dev/null 2>&1; then
            return
        fi
        kill -0 "$shell_pid" 2>/dev/null || break
        sleep 0.25
    done
    return 1
}
wait_verify() {
    for ((attempt=0; attempt<40; attempt++)); do
        if "$desktop" verify "$@" > "$work/verify.log" 2>&1; then
            cat "$work/verify.log"
            return
        fi
        sleep 0.25
    done
    cat "$work/verify.log" >&2
    return 1
}
apply_pending() {
    local pending=0
    "$desktop" apply "$@" || pending=$?
    [[ "$pending" -eq 2 ]]
}
snapshot() {
    for path in desktop/wm/keybindings mutter/wayland/keybindings shell/keybindings settings-daemon/plugins/media-keys shell/extensions/dash-to-dock shell/extensions/forge/keybindings; do
        dconf dump "/org/gnome/$path/"
    done
}

"$desktop" apply
start_shell initial
apply_pending extensions
stop_shell
start_shell extensions
wait_verify extensions
apply_pending panel
stop_shell
start_shell panel
wait_verify panel
apply_pending tiling
stop_shell
start_shell tiling
wait_verify tiling
wait_verify panel
wait_verify extensions
mkdir -p "$XDG_CONFIG_HOME/Code/User"
gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'latam')]"
snapshot > "$work/before.dconf"
sha256sum "$state/active.json" "$state/extensions-active/receipt.json" "$state/panel-active/receipt.json" "$state/tiling-active/receipt.json" > "$work/base.sha256"
"$desktop" apply dock
"$desktop" apply keybindings
# Simular la fila de un perfil aplicado antes de retirar el complemento.
python3 - "$state/keybindings-active.json" "$repo" <<'PYTEST'
import json
from pathlib import Path
import sys
receipt = Path(sys.argv[1])
data = json.loads(receipt.read_text())
link = Path.home() / ".local/share/guts-desktop/gks/tmux.conf"
source = str(Path(sys.argv[2]) / "config/tmux/keybindings.gks.conf")
link.symlink_to(source)
assert not link.exists() and link.is_symlink()
data["files"].append({"path": str(link), "type": "link", "before": None,
                      "original": None, "after": source, "mode": 0o644})
receipt.write_text(json.dumps(data))
PYTEST
sha256sum "$state/dock-active.json" "$state/keybindings-active.json" > "$work/new.sha256"
"$desktop" apply dock
"$desktop" apply keybindings
[[ ! -L "$HOME/.local/share/guts-desktop/gks/tmux.conf" ]]
sha256sum -c "$work/new.sha256"
stop_shell
start_shell after --automation-script "$repo/tests/gnome-desktop-gks.js"
wait_verify dock
wait_verify keybindings
wait_verify tiling
wait_verify panel
wait_verify extensions
"$desktop" verify
for ((attempt=0; attempt<140; attempt++)); do
    if [[ -f "$work/gks-tested" ]]; then break; fi
    kill -0 "$shell_pid" 2>/dev/null || break
    sleep 0.25
done
[[ -f "$work/gks-tested" ]]
"$desktop" revert dock
"$desktop" verify keybindings
"$desktop" revert keybindings
"$desktop" verify
wait_verify tiling
wait_verify panel
wait_verify extensions
sha256sum -c "$work/base.sha256"
diff -u "$work/before.dconf" <(snapshot)
[[ ! -e "$XDG_CONFIG_HOME/Code/User/keybindings.json" ]]
touch "$work/gks-reverted"
wait "$shell_pid"
shell_pid=""
if rg -i 'JS ERROR|TypeError|ReferenceError|error activating|error initializing' "$work/after.shell.log"; then
    exit 1
fi
rg '^GKS:|^Dock:' "$work/after.shell.log"
TEST
