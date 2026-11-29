#!/usr/bin/env bash
# GUTS Dotfiles: artefacto versionado de treesitter-cli, integridad y activacion C3/C4.
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
source "$DOTFILES_ROOT/lib/platform.sh"
source "$DOTFILES_ROOT/lib/state.sh"
source "$DOTFILES_ROOT/lib/links.sh"
source "$DOTFILES_ROOT/lib/artifacts.sh"

dotfiles_artifact_install treesitter-cli
