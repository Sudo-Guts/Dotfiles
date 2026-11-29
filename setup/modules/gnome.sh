#!/usr/bin/env bash

# GUTS Dotfiles: GNOME queda reservado para Desktop.
# La integracion historica de atajos esta suspendida hasta que exista
# una operacion explicita, validada y recuperable para el perfil grafico.
# No consultar la sesion ni leer, escribir o restaurar ajustes GSettings.

source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"

die "Integracion GNOME suspendida: el perfil grafico independiente de Core todavia no esta implementado. Se conservan las preferencias existentes."
