#!/usr/bin/env bash
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
capture="${GUTS_PANEL_CAPTURE_DIR:-}"
trap 'rm -rf -- "$work"' EXIT
mkdir -m 700 -- "$work"/{config,data,cache,runtime,state,Desktop}
printf 'user-db:user\n' > "$work/profile"
export HOME="$work"
export XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache"
export XDG_RUNTIME_DIR="$work/runtime" XDG_STATE_HOME="$work/state" DCONF_PROFILE="$work/profile"
export GSETTINGS_BACKEND=dconf XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland
export GUTS_PANEL_TEST_DIR="$work"

dbus-run-session -- bash -Eeuo pipefail -s -- "$repo" "$capture" <<'TEST'
repo="$1"
capture="$2"
desktop="$repo/bin/dotfiles-desktop"
work="$GUTS_PANEL_TEST_DIR"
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
protected_settings() {
    for path in desktop/interface desktop/background desktop/wm/keybindings shell/extensions/dash-to-dock \
        shell/extensions/space-bar shell/extensions/vitals; do
        dconf dump "/org/gnome/$path/"
    done
}

"$desktop" apply
start_shell initial
apply_pending extensions
stop_shell
start_shell before
wait_verify extensions
protected_settings > "$work/protected"
dconf dump /org/gnome/shell/extensions/openbar/ > "$work/openbar.before"
sha256sum "$state/active.json" "$state/extensions-active/receipt.json" > "$work/previous.sha256"
apply_pending panel
sha256sum "$state/panel-active/receipt.json" > "$work/panel.sha256"
apply_pending panel
sha256sum -c "$work/panel.sha256"
stop_shell

start_shell after --automation-script "$repo/tests/gnome-desktop-panel.js"
wait_verify panel
wait_verify extensions
for ((attempt=0; attempt<100; attempt++)); do
    if [[ -f "$work/panel-tested" ]]; then
        break
    fi
    kill -0 "$shell_pid" 2>/dev/null || break
    sleep 0.25
done
[[ -f "$work/panel-tested" ]]
"$desktop" apply panel
sha256sum -c "$work/panel.sha256"
diff -u "$work/protected" <(protected_settings)
"$desktop" revert panel
"$desktop" revert panel
"$desktop" verify
wait_verify extensions
sha256sum -c "$work/previous.sha256"
diff -u "$work/protected" <(protected_settings)
diff -u "$work/openbar.before" <(dconf dump /org/gnome/shell/extensions/openbar/)
[[ ! -e "$XDG_CONFIG_HOME/gtk-3.0/gtk.css" && ! -e "$XDG_CONFIG_HOME/gtk-4.0/gtk.css" ]]
[[ ! -e "$XDG_DATA_HOME/gnome-shell/extensions/openbar@neuromorph" ]]
touch "$work/panel-reverted"
wait "$shell_pid"
shell_pid=""
if rg -i 'JS ERROR|TypeError|ReferenceError|error activating|error initializing' "$work/after.shell.log"; then
    exit 1
fi
rg '^Panel x=|^Maximized:|^Tiled:|^B3.3:' "$work/after.shell.log"
if [[ -n "$capture" ]]; then
    cp -- "$work/maximized.png" "$work/tiled.png" "$capture/"
fi
TEST
