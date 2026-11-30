#!/usr/bin/env bash
# Un solo artefacto para HDL, formal y sintesis, sin PATH global.
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
source "$DOTFILES_ROOT/lib/platform.sh"
source "$DOTFILES_ROOT/lib/state.sh"
source "$DOTFILES_ROOT/lib/links.sh"
source "$DOTFILES_ROOT/lib/artifacts.sh"
dotfiles_packages_install_module oss-cad
dotfiles_artifact_install oss-cad
