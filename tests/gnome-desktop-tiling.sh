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
export GUTS_TILING_TEST_DIR="$work"
unset DISPLAY WAYLAND_DISPLAY
export GDK_BACKEND=wayland

dbus-run-session -- bash -Eeuo pipefail -s -- "$repo" <<'TEST'
repo="$1"
desktop="$repo/bin/dotfiles-desktop"
work="$GUTS_TILING_TEST_DIR"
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
    for path in desktop/wm/ mutter/ shell/extensions/forge/ shell/extensions/tiling-assistant/; do
        dconf dump "/org/gnome/$path"
    done
    gsettings get org.gnome.shell enabled-extensions
    gsettings get org.gnome.shell disabled-extensions
}

cat > "$work/sample.vcd" <<'VCD'
$timescale 1ns $end
$scope module top $end
$var wire 1 ! clock $end
$upscope $end
$enddefinitions $end
#0
0!
#10
1!
#20
0!
VCD

cat > "$work/dialog.js" <<'JS'
import Gtk from 'gi://Gtk?version=3.0';
Gtk.init(null);
const parent = new Gtk.Window({title: 'GUTS B4.1 Parent', default_width: 400, default_height: 300});
const dialog = new Gtk.Dialog({title: 'GUTS B4.1 Dialog', transient_for: parent, modal: true});
dialog.add_button('OK', Gtk.ResponseType.OK);
dialog.connect('response', () => dialog.destroy());
parent.connect('destroy', () => Gtk.main_quit());
parent.show_all();
dialog.show_all();
Gtk.main();
JS

"$desktop" apply
start_shell initial
apply_pending extensions
stop_shell
start_shell extensions
wait_verify extensions
apply_pending panel
stop_shell
start_shell before
wait_verify panel
gnome-extensions list --active | rg -Fx 'tiling-assistant@ubuntu.com'
snapshot > "$work/before.dconf"
sha256sum "$state/active.json" "$state/extensions-active/receipt.json" "$state/panel-active/receipt.json" > "$work/previous.sha256"
apply_pending tiling
sha256sum "$state/tiling-active/receipt.json" > "$work/tiling.sha256"
apply_pending tiling
sha256sum -c "$work/tiling.sha256"
if gnome-extensions list --active | rg -Fx 'tiling-assistant@ubuntu.com'; then exit 1; fi
stop_shell

start_shell after --automation-script "$repo/tests/gnome-desktop-tiling.js"
wait_verify tiling
for ((attempt=0; attempt<260; attempt++)); do
    if [[ -f "$work/tiling-tested" ]]; then break; fi
    kill -0 "$shell_pid" 2>/dev/null || break
    sleep 0.25
done
[[ -f "$work/tiling-tested" ]]
"$desktop" apply tiling
sha256sum -c "$work/tiling.sha256"
"$desktop" revert tiling
"$desktop" revert tiling
gnome-extensions list --active | rg -Fx 'tiling-assistant@ubuntu.com'
"$desktop" verify
wait_verify panel
wait_verify extensions
sha256sum -c "$work/previous.sha256"
diff -u "$work/before.dconf" <(snapshot)
[[ ! -e "$XDG_CONFIG_HOME/forge" && ! -e "$XDG_DATA_HOME/gnome-shell/extensions/forge@jmmaranan.com" ]]
touch "$work/tiling-reverted"
wait "$shell_pid"
shell_pid=""
if rg -i 'JS ERROR|TypeError|ReferenceError|error activating|error initializing' "$work/after.shell.log"; then
    exit 1
fi
rg '^B4.1:|^Wayland |^Área de trabajo' "$work/after.shell.log"
TEST
