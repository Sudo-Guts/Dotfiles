#!/usr/bin/env bash
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
mkdir -m 700 -- "$work"/{config,data,cache,runtime,state}
mkdir -m 700 -- "$work/Desktop"
printf 'user-db:user\n' > "$work/profile"
export HOME="$work"
export XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache"
export XDG_RUNTIME_DIR="$work/runtime" XDG_STATE_HOME="$work/state" DCONF_PROFILE="$work/profile"
export GSETTINGS_BACKEND=dconf XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland

dbus-run-session -- bash -Eeuo pipefail -s -- "$repo/bin/dotfiles-desktop" "$work" <<'TEST'
desktop="$1"
work="$2"
state="$XDG_STATE_HOME/guts-desktop/gnome"
root="$XDG_DATA_HOME/gnome-shell/extensions"
shortcut=/org/gnome/desktop/wm/keybindings/move-to-workspace-1
shell_pid=""
stop_shell() {
    if [[ -n "$shell_pid" ]]; then
        kill "$shell_pid" 2>/dev/null || true
        wait "$shell_pid" 2>/dev/null || true
        shell_pid=""
    fi
}
trap stop_shell EXIT
start_shell() {
    gnome-shell --headless --wayland --virtual-monitor 1280x720 --sm-disable --no-x11 --mode=ubuntu > "$work/$1.log" 2>&1 &
    shell_pid=$!
    for ((attempt=0; attempt<60; attempt++)); do
        if gdbus call --session --timeout 1 --dest org.gnome.Shell --object-path /org/gnome/Shell \
            --method org.freedesktop.DBus.Properties.Get org.gnome.Shell ShellVersion >/dev/null 2>&1; then
            return
        fi
        kill -0 "$shell_pid" 2>/dev/null || break
        sleep 0.25
    done
    cat "$work/$1.log" >&2
    return 1
}

"$desktop" apply
b31="$(sha256sum "$state/active.json")"
start_shell before
dconf write "$shortcut" "['<Super>F1']"
if "$desktop" apply extensions; then
    printf 'Se esperaba proteger el atajo personalizado.\n' >&2
    exit 1
fi
[[ "$(dconf read "$shortcut")" == "['<Super>F1']" && ! -e "$state/extensions-active" ]]
dconf reset "$shortcut"
snapshot_dconf() {
    dconf dump /org/gnome/desktop/wm/
    for ext in space-bar vitals; do
        dconf dump "/org/gnome/shell/extensions/$ext/"
    done
    gsettings get org.gnome.shell enabled-extensions
    gsettings get org.gnome.shell disabled-extensions
}
snapshot_dconf > "$work/baseline.dconf"
status=0
"$desktop" apply extensions || status=$?
[[ "$status" -eq 2 ]]
receipt="$(sha256sum "$state/extensions-active/receipt.json")"
status=0
"$desktop" apply extensions || status=$?
[[ "$status" -eq 2 && "$(sha256sum "$state/extensions-active/receipt.json")" == "$receipt" ]]
stop_shell
start_shell after
for ((attempt=0; attempt<30; attempt++)); do
    if "$desktop" verify extensions > "$work/verify.log" 2>&1; then
        break
    fi
    sleep 0.25
done
cat "$work/verify.log"
"$desktop" verify extensions
"$desktop" apply extensions
sleep 6
"$desktop" verify extensions
[[ "$(sha256sum "$state/extensions-active/receipt.json")" == "$receipt" ]]
[[ "$(gsettings get org.gnome.shell disable-extension-version-validation)" == false ]]
"$desktop" revert extensions
"$desktop" revert extensions
"$desktop" verify
diff -u "$work/baseline.dconf" <(snapshot_dconf)
[[ "$(sha256sum "$state/active.json")" == "$b31" ]]
if [[ -n "$(gnome-extensions list --user)" ]]; then
    gnome-extensions list --user >&2
    exit 1
fi
[[ ! -e "$root/space-bar@luchrioh" && ! -e "$root/Vitals@CoreCoding.com" ]]
if rg -i '(JS ERROR|TypeError|ReferenceError|error activating|error initializing)' "$work/after.log" > "$work/after-errors"; then
    rg -i '(JS ERROR|TypeError|ReferenceError|error activating|error initializing)' "$work/before.log" > "$work/before-errors" || true
    diff -u <(sed -E 's/^[^:]+: (JS ERROR)/\1/' "$work/before-errors" | sort -u) \
        <(sed -E 's/^[^:]+: (JS ERROR)/\1/' "$work/after-errors" | sort -u)
fi
printf 'B3.2: ambas extensiones activas en Wayland, idempotencia y reversión exacta verificadas.\n'
TEST
