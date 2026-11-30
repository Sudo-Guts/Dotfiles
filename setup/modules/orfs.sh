#!/usr/bin/env bash
# Fuente ORFS verificada, no construye ni ejecuta setup upstream.
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
source "$DOTFILES_ROOT/lib/platform.sh"
source "$DOTFILES_ROOT/lib/state.sh"
source "$DOTFILES_ROOT/lib/links.sh"
source "$DOTFILES_ROOT/lib/artifacts.sh"
dotfiles_packages_install_module orfs
dotfiles_artifact_install orfs
