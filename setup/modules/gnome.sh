#!/usr/bin/env bash

# GUTS Dotfiles: GNOME queda reservado para Desktop.
# El instalador historico de Core permanece suspendido. Desktop tiene su propia CLI.
# No consultar la sesion ni leer, escribir o restaurar ajustes GSettings.

source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"

die "Integracion GNOME suspendida en Core. Usa bin/dotfiles-desktop para gestionar el perfil grafico."
