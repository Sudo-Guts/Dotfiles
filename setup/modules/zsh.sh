#!/usr/bin/env bash
# Versiones Git fijadas de Oh My Zsh y plugins. .zshrc queda en el manifiesto.
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
source "$DOTFILES_ROOT/lib/state.sh"
source "$DOTFILES_ROOT/lib/links.sh"
source "$DOTFILES_ROOT/lib/zsh-revisions.sh"

dotfiles_zsh_install
