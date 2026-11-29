#!/usr/bin/env bash

# GUTS Dotfiles: Git y GitHub CLI, configuracion global selectiva.
# Los valores objetivo se declaran en lib/git-config.sh. El indice conserva
# solo las claves gestionadas, nunca identidades ni credenciales.

source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
source "$DOTFILES_ROOT/lib/state.sh"
source "$DOTFILES_ROOT/lib/links.sh"
source "$DOTFILES_ROOT/lib/git-config.sh"

dotfiles_state_paths
dotfiles_links_validate_paths
dotfiles_git_config_preflight
dotfiles_state_lock paths
dotfiles_backups_require_ready
export DOTFILES_OPERATION="${DOTFILES_OPERATION:-install}"
if [[ -z "${DOTFILES_OPERATION_COMMIT:-}" && -e "$DOTFILES_ROOT/.git" ]]; then
    DOTFILES_OPERATION_COMMIT="$(dotfiles_git_read rev-parse --verify HEAD 2>/dev/null || true)"
    export DOTFILES_OPERATION_COMMIT
fi

apt_install_module git
dotfiles_git_config_apply

log "Git configurado."
log "Identidad, credenciales y autenticación permanecen sin cambios."
