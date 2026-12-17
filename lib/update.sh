#!/usr/bin/env bash
# Validar los scripts y datos de la revision candidata en un archivo extraido,
# no en el arbol vivo. Solo se ejecuta el preflight, nunca sus instaladores.
dotfiles_update_validate() (
    local candidate="$1" live="$DOTFILES_ROOT" file unexpected
    shift
    work="$(mktemp -d)" || die "No se pudo preparar la validacion candidata."
    trap 'rm -rf -- "$work"' EXIT
    log "Validando revision candidata $candidate sin aplicar instaladores..."
    command git -C "$live" archive --format=tar "$candidate" |
        tar -xf - -C "$work" || die "No se pudo extraer la revision candidata."
    for file in bin lib setup; do
        [[ -d "$work/$file" && ! -L "$work/$file" ]] || die "Revision candidata sin directorio valido: $file"
    done
    unexpected="$(find "$work/bin" "$work/lib" "$work/setup" ! -type d ! -type f -print -quit)"
    [[ -z "$unexpected" ]] || die "Revision candidata con objeto de codigo incompatible: $unexpected"
    for file in bin/dotfiles bin/doctor.sh lib/common.sh lib/state.sh lib/update.sh lib/modules.sh lib/links.sh lib/plan.sh \
                lib/backups.sh lib/git-config.sh lib/platform.sh lib/packages.sh lib/packages/apt.sh \
                lib/artifacts.sh lib/archive.py setup/artifacts.conf lib/zsh-revisions.sh setup/zsh-revisions.conf setup/mason-audit.lua \
                setup/manifest.sh setup/modules.conf setup/versions.sh; do
        [[ -f "$work/$file" && ! -L "$work/$file" &&
           "$(realpath -e -- "$work/$file")" == "$work/$file" ]] ||
            die "Revision candidata incompatible: falta un archivo regular $file."
    done
    local -a scripts=()
    mapfile -d '' -t scripts < <(find "$work/bin" "$work/lib" "$work/setup" -type f \( -name '*.sh' -o -name dotfiles \) -print0)
    for file in "${scripts[@]}"; do bash -n "$file" || die "Sintaxis invalida en revision candidata: ${file#"$work/"}"; done
    source "$work/lib/common.sh"
    # Lo consume la función importada de validación o estado.
    # shellcheck disable=SC2034
    DOTFILES_VALIDATE_LIVE_ROOT="$live"
    source "$work/lib/state.sh"
    source "$work/lib/modules.sh"
    source "$work/lib/links.sh"
    source "$work/lib/plan.sh"
    export DOTFILES_UPDATE=1
    dotfiles_platform_preflight update
    dotfiles_state_load
    dotfiles_modules_request "$@"
    dotfiles_apply_preflight
    log "Revision candidata validada: $candidate."
)

# Conservar el historial y el estado anterior. El candidato exacto, no una
# referencia que pueda moverse, se valida antes de avanzar el arbol vivo.
dotfiles_update_sync() {
    local head branch upstream remote candidate target revision=""
    head="$(dotfiles_git_head)"
    dotfiles_git_clean
    branch="$(git -C "$DOTFILES_ROOT" symbolic-ref --quiet --short HEAD)" || die "Update requiere una rama, no un HEAD separado."
    upstream="$(git -C "$DOTFILES_ROOT" rev-parse --symbolic-full-name '@{upstream}' 2>/dev/null)" || die "La rama $branch no tiene upstream configurado."
    remote="$(git -C "$DOTFILES_ROOT" config --get "branch.$branch.remote")"
    if [[ "$remote" != . ]]; then
        log "Buscando cambios de $upstream..."
        git -C "$DOTFILES_ROOT" fetch -- "$remote"
    fi
    dotfiles_git_clean
    [[ "$(dotfiles_git_head)" == "$head" && "$(git -C "$DOTFILES_ROOT" symbolic-ref --short HEAD)" == "$branch" ]] || die "La rama cambió durante la actualización; vuelve a intentarlo."
    candidate="$(git -C "$DOTFILES_ROOT" rev-parse --verify "$upstream")"
    if git -C "$DOTFILES_ROOT" merge-base --is-ancestor "$head" "$candidate"; then
        target="$candidate"
    elif git -C "$DOTFILES_ROOT" merge-base --is-ancestor "$candidate" "$head"; then
        target="$head"
        log "La rama ya contiene el upstream; se conservan los commits locales."
    else
        die "La rama y su upstream divergieron; update no los fusionará."
    fi
    dotfiles_state_guard "$target"
    # shellcheck disable=SC2154 # Solicitudes parseadas por bin/dotfiles.
    dotfiles_update_validate "$target" "${requested_modules[@]}"
    dotfiles_git_clean
    [[ "$(dotfiles_git_head)" == "$head" && "$(git -C "$DOTFILES_ROOT" symbolic-ref --short HEAD)" == "$branch" ]] ||
        die "El arbol cambio durante la validacion candidata."
    # Registrar el avance antes de hacer visible el nuevo contenido mediante
    # enlaces al repositorio. No se promete atomicidad de toda la instalacion.
    export DOTFILES_OPERATION=update DOTFILES_OPERATION_COMMIT="$target" DOTFILES_OPERATION_PREVIOUS="$DOTFILES_APPLIED_COMMIT"
    if [[ "$head" != "$target" ]]; then
        if ! dotfiles_backup_find revision "$DOTFILES_ROOT" ||
           [[ "$DOTFILES_BACKUP_STATUS" != prepared ||
              "${DOTFILES_BACKUP[before]}" != "$head" || "${DOTFILES_BACKUP[after]}" != "$target" ]]; then
            dotfiles_backup_begin revision repository "$DOTFILES_ROOT" "" commit "$head" "$target" ""
        fi
        revision="$DOTFILES_BACKUP_ID"
        log "Avance registrado: $revision; anterior=$head; candidato=$target."
    fi
    dotfiles_modules_request "${requested_modules[@]}"
    # Lo consume la función importada de validación o estado.
    # shellcheck disable=SC2034
    DOTFILES_PENDING_COMMIT="$target"
    dotfiles_state_write
    git -C "$DOTFILES_ROOT" merge --ff-only "$target"
    dotfiles_git_clean
    [[ "$(dotfiles_git_head)" == "$target" && "$(git -C "$DOTFILES_ROOT" symbolic-ref --short HEAD)" == "$branch" ]] ||
        die "El avance no coincide con la revision validada; se conserva estado pendiente."
    if [[ -n "$revision" ]]; then dotfiles_backup_status "$revision" advanced; fi
    DOTFILES_UPDATE_APPLY_COMMIT="$target"
    export DOTFILES_UPDATE_APPLY_COMMIT
    export DOTFILES_UPDATE_REPO="$DOTFILES_ROOT"
    log "Aplicando la revisión $DOTFILES_UPDATE_APPLY_COMMIT con su código actualizado..."
    exec bash "$DOTFILES_ROOT/bin/dotfiles" update "$@"
}
