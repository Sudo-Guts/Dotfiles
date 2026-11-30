#!/usr/bin/env bash
# Rueda KLayout fijada; sin pip global.
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
source "$DOTFILES_ROOT/lib/platform.sh"
source "$DOTFILES_ROOT/lib/state.sh"
source "$DOTFILES_ROOT/lib/links.sh"
source "$DOTFILES_ROOT/lib/artifacts.sh"
dotfiles_packages_install_module klayout-python
dotfiles_artifact_install klayout-python
