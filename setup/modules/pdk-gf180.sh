#!/usr/bin/env bash
# Datos PDK versionados, sin escribir /opt.
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
source "$DOTFILES_ROOT/lib/platform.sh"
source "$DOTFILES_ROOT/lib/state.sh"
source "$DOTFILES_ROOT/lib/links.sh"
source "$DOTFILES_ROOT/lib/artifacts.sh"
dotfiles_packages_install_module pdk-gf180
dotfiles_artifact_install pdk-gf180
