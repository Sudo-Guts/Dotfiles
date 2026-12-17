#!/usr/bin/env bash
set -Eeuo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cli="$repo/bin/dotfiles"

# =============================================================================
#  Contrato público de la interfaz de comandos
# =============================================================================

fail() {
    printf '[error] Prueba de CLI: %s\n' "$1" >&2
    exit 1
}

expect_rejection() {
    local description="$1"
    local output
    shift

    if output="$(bash "$cli" "$@" 2>&1)"; then
        fail "$description: se aceptó una combinación inválida"
    fi
    [[ "$output" == *'[error]'* ]] || fail "$description: falta un mensaje de error"
}

help_text="$(bash "$cli" help)"
[[ -n "$help_text" ]] || fail 'La ayuda está vacía'
[[ "$(bash "$cli")" == "$help_text" ]] || fail 'La ayuda predeterminada es diferente'
[[ "$(bash "$cli" --help)" == "$help_text" ]] || fail '--help es diferente'
[[ "$(bash "$cli" -h)" == "$help_text" ]] || fail '-h es diferente'
[[ "$(bash "$cli" install --help)" == "$help_text" ]] || fail 'install --help es diferente'
[[ "$(bash "$cli" plan --help)" == "$help_text" ]] || fail 'plan --help es diferente'
[[ "$help_text" == *"plan      Planifica install"* ]] || fail 'Falta documentar plan'
# C2 retira el comportamiento automatico; --with-gnome es solo un alias.
[[ "$help_text" == *"Alias histórico sin efecto"* ]] || fail 'Falta documentar el alias GNOME'
[[ "$help_text" == *"GNOME es independiente de Core"* ]] || fail 'Falta documentar la separación de GNOME'
[[ "$help_text" != *"configura Ctrl+T para Kitty de forma automática"* ]] || fail 'La ayuda anuncia la integración retirada'

for option in --with-riscv --with-gnome --change-shell --migrate-state; do
    [[ "$help_text" == *"$option"* ]] || fail "La ayuda no documenta $option"
done

for name in avr docker apache ssh tmux fastfetch; do
    [[ "$help_text" != *"--with-$name"* ]] || fail "La ayuda anuncia el módulo retirado $name"
    expect_rejection "Módulo retirado $name" install "--with-$name"
done

# El parser debe rechazar entradas inválidas sin iniciar instalaciones.
expect_rejection 'Opción desconocida' install --with-unknown
expect_rejection 'Opción desconocida en update' update --with-unknown
expect_rejection 'Opción desconocida en plan' plan --with-unknown
expect_rejection 'OpenROAD no es opcional' plan --with-openroad
expect_rejection 'ORFS experimental no es opcional' install --with-orfs
expect_rejection 'Signoff no es opcional' update --with-vlsi-signoff
expect_rejection 'HDL pertenece al núcleo en plan' plan --with-hdl
expect_rejection 'Python pertenece al núcleo en plan' plan --with-python
expect_rejection 'Flag opcional vacío' install --with-
expect_rejection 'HDL pertenece al núcleo' install --with-hdl
expect_rejection 'Python pertenece al núcleo' install --with-python
expect_rejection 'Cambio de shell en update' update --change-shell
expect_rejection 'Migración en update' update --migrate-state
expect_rejection 'Argumentos de doctor' doctor --with-avr
expect_rejection 'Argumentos de link' link --with-avr
expect_rejection 'Desktop todavia no implementado' desktop apply
expect_rejection 'Respaldo sin identificador' restore
expect_rejection 'Ruta arbitraria no es un identificador' restore ../outside --dry-run
expect_rejection 'Opcion de restauracion desconocida' restore 000000000001 --force
expect_rejection 'Demasiados argumentos de backups' backups a b
expect_rejection 'Migracion de huellas sin dispositivo' integrity-migrate --dry-run
expect_rejection 'Dispositivo historico invalido' integrity-migrate --legacy-device abc
expect_rejection 'Dispositivo historico repetido' integrity-migrate --legacy-device 43 --legacy-device 42
expect_rejection 'Sin bypass de huellas' integrity-migrate --legacy-device 43 --force
expect_rejection 'Comando desconocido' comando-desconocido

printf 'CLI: ayuda, opciones existentes y rechazo de argumentos inválidos verificados.\n'
