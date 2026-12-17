#!/usr/bin/env bash
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
desktop="$repo/bin/dotfiles-desktop"
test_home="$(mktemp -d)"
trap 'rm -rf -- "$test_home"' EXIT

mkdir -m 700 -- "$test_home/config" "$test_home/state" "$test_home/runtime"
printf 'user-db:user\n' > "$test_home/dconf-profile"
export XDG_CONFIG_HOME="$test_home/config" XDG_STATE_HOME="$test_home/state"
export XDG_RUNTIME_DIR="$test_home/runtime" DCONF_PROFILE="$test_home/dconf-profile"
export GSETTINGS_BACKEND=dconf XDG_CURRENT_DESKTOP=ubuntu:GNOME

dbus-run-session -- bash -Eeuo pipefail -s -- "$desktop" <<'TEST'
desktop="$1"
state="$XDG_STATE_HOME/guts-desktop/gnome"
dock=/org/gnome/shell/extensions/dash-to-dock
interface=/org/gnome/desktop/interface
favorites=/org/gnome/shell/favorite-apps

dconf write "$dock/dock-position" "'RIGHT'"
dconf write "$favorites" "['guts-zen.desktop']"
dconf write "$interface/enable-animations" false
before="$(dconf dump /)"
if "$desktop" verify; then
    printf 'El perfil inicial no debería pasar la comprobación.\n' >&2
    exit 1
fi
[[ ! -e "$state" ]]

"$desktop" apply
"$desktop" verify
[[ "$(stat -c %a -- "$state/active.json")" == 600 ]]
[[ "$(dconf read "$dock/dock-position")" == "'BOTTOM'" ]]
[[ "$(dconf read "$interface/enable-animations")" == false ]]
[[ "$(dconf read "$favorites")" == "['guts-zen.desktop']" ]]
digest="$(sha256sum "$state/active.json")"
"$desktop" apply
[[ "$(sha256sum "$state/active.json")" == "$digest" ]]

dconf write "$dock/dock-position" "'TOP'"
drifted="$(dconf dump /)"
if "$desktop" revert || "$desktop" apply; then
    printf 'La operación no debería sobrescribir un cambio local.\n' >&2
    exit 1
fi
[[ "$(dconf dump /)" == "$drifted" ]]
[[ "$(sha256sum "$state/active.json")" == "$digest" ]]

dconf write "$dock/dock-position" "'BOTTOM'"
# Simula una reversión interrumpida tras haber restaurado una clave.
dconf reset "$interface/clock-show-weekday"
"$desktop" revert
"$desktop" revert
[[ "$(dconf dump /)" == "$before" ]]
[[ ! -e "$state/active.json" ]]
[[ "$(find "$state" -name '*.restored.json' | wc -l)" -eq 1 ]]
printf 'GNOME Desktop: aplicación, idempotencia, conflictos y reversión exacta verificados.\n'
TEST
