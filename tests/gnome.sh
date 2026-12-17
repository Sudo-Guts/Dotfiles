#!/usr/bin/env bash
set -Eeuo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
module="$repo/setup/modules/gnome.sh"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

# C2 suspende el instalador interno anterior. Se reemplaza su contrato de
# escritura por rechazo explicito, incluso si el usuario lo llama directamente.
# Las preferencias de prueba son archivos ficticios, no una base dconf real.
mkdir -p "$work/bin" "$work/home" "$work/config/dconf"
export HOME="$work/home" XDG_CONFIG_HOME="$work/config"
export XDG_STATE_HOME="$work/state" XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache"
export GNOME_TEST_LOG="$work/gsettings.log"
export GNOME_TEST_SHORTCUTS="$work/config/dconf/user"
export PATH="$work/bin:$PATH"
export DBUS_SESSION_BUS_ADDRESS=unix:path="$work/no-bus"

cat > "$work/bin/gsettings" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GNOME_TEST_LOG"
# Cualquier acceso a preferencias es inesperado y queda registrado.
if [[ "${1:-}" == set || "${1:-}" == reset || "${1:-}" == reset-recursively ]]; then
    printf 'escritura inesperada\n' > "$GNOME_TEST_SHORTCUTS"
fi
exit 97
MOCK
chmod +x "$work/bin/gsettings"

printf 'atajo existente: Super+Return\nguts-kitty: personalizado\n' > "$GNOME_TEST_SHORTCUTS"
cp -- "$GNOME_TEST_SHORTCUTS" "$work/shortcuts-before"
before="$(stat -c '%a %s %y' -- "$GNOME_TEST_SHORTCUTS")"

# Una sesion de escritorio nunca activa el modulo. No se introduce un segundo
# grafo: se emplean las funciones reales del manifiesto y su selector.
for desktop in 'ubuntu:GNOME' GNOME '' NOTGNOME XFCE; do
    for historical in 0 1; do
        env XDG_CURRENT_DESKTOP="$desktop" DOTFILES_WITH_GNOME="$historical" \
            bash -c '
                source "$1/lib/common.sh"
                source "$1/lib/modules.sh"
                if dotfiles_module_enabled gnome; then die "GNOME pertenece a Core."; fi
                dotfiles_modules_request riscv
                [[ "$DOTFILES_WITH_GNOME" == "$2" ]]
                [[ " ${DOTFILES_SELECTED_MODULES[*]} " != *" gnome "* ]]
                [[ "$DOTFILES_NVIM_MODULES" == "${DOTFILES_SELECTED_MODULES[*]}" ]]
                for required in kitty cpp python hdl nvim-tools riscv; do
                    [[ " ${DOTFILES_SELECTED_MODULES[*]} " == *" $required "* ]]
                done
            ' bash "$repo" "$historical"
        # El instalador anterior queda reservado; ni una invocacion directa
        # en una sesion GNOME puede cambiar los atajos sin el futuro perfil.
        if output="$(env XDG_CURRENT_DESKTOP="$desktop" DOTFILES_WITH_GNOME="$historical" bash "$module" 2>&1)"; then
            printf '[error] GNOME: el instalador suspendido devolvio exito.\n' >&2
            exit 1
        fi
        [[ "$output" == *"Integracion GNOME suspendida"* ]]
    done
done

cmp -- "$GNOME_TEST_SHORTCUTS" "$work/shortcuts-before"
[[ "$(stat -c '%a %s %y' -- "$GNOME_TEST_SHORTCUTS")" == "$before" ]]
[[ ! -e "$GNOME_TEST_LOG" && ! -e "$XDG_STATE_HOME" ]]
printf 'GNOME: selector independiente e instalador historico suspendido; preferencias intactas.\n'
