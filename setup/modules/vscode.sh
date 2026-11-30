#!/usr/bin/env bash
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
apt_install_module vscode
source "$DOTFILES_ROOT/lib/platform.sh"
source "$DOTFILES_ROOT/lib/state.sh"
source "$DOTFILES_ROOT/lib/links.sh"
source "$DOTFILES_ROOT/lib/artifacts.sh"
dotfiles_artifact_install vscode
