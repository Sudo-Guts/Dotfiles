#!/usr/bin/env bash
# Unico inventario de claves globales gestionadas. No se respaldan archivos
# completos ni se leen valores de identidad, credenciales o autenticacion.
DOTFILES_GIT_KEYS=(push.autoSetupRemote fetch.prune pull.rebase rerere.enabled color.ui column.ui branch.sort tag.sort)
DOTFILES_GIT_TARGETS=(true true true true auto auto -committerdate version:refname)

dotfiles_git_config_file() {
    local home="$HOME/.gitconfig" xdg="${XDG_CONFIG_HOME:-$HOME/.config}/git/config" candidate dst
    [[ -z "${GIT_CONFIG:-}" ]] || die "GIT_CONFIG reemplaza el ambito de consulta; desactivalo antes de gestionar Git global."
    if [[ ${GIT_CONFIG_GLOBAL+x} ]]; then
        candidate="$GIT_CONFIG_GLOBAL"
    elif [[ ! -e "$home" && ! -L "$home" && ( -e "$xdg" || -L "$xdg" ) ]]; then
        candidate="$xdg"
    else
        candidate="$home"
    fi
    DOTFILES_GIT_CONFIG_FILE="$(dotfiles_checked_destination "$candidate")" ||
        die "Ruta global Git incompatible: $candidate"
    [[ ! -L "$DOTFILES_GIT_CONFIG_FILE" &&
       ( ! -e "$DOTFILES_GIT_CONFIG_FILE" || ( -f "$DOTFILES_GIT_CONFIG_FILE" && -r "$DOTFILES_GIT_CONFIG_FILE" ) ) ]] ||
        die "Archivo global Git incompatible: $DOTFILES_GIT_CONFIG_FILE"
    dotfiles_path_owner "$DOTFILES_GIT_CONFIG_FILE"
    dotfiles_path_writable_dir "$(dirname -- "$DOTFILES_GIT_CONFIG_FILE")"
    [[ ! -e "$DOTFILES_GIT_CONFIG_FILE.lock" && ! -L "$DOTFILES_GIT_CONFIG_FILE.lock" ]] ||
        die "Git config tiene un bloqueo existente: $DOTFILES_GIT_CONFIG_FILE.lock"
    for dst in "${DOTFILES_LINK_EFFECTIVE[@]}"; do
        [[ "$DOTFILES_GIT_CONFIG_FILE" != "$dst" && "$DOTFILES_GIT_CONFIG_FILE" != "$dst/"* &&
           "$dst" != "$DOTFILES_GIT_CONFIG_FILE/"* ]] || die "Git config superpuesto a un enlace gestionado."
    done
}

# Leer los NUL y el código de salida en el mismo flujo. Evita depender
# de wait sobre una sustitución de proceso que Bash puede haber recogido
# al cerrar el descriptor (intermitente bajo carga). Sin archivos temporales.
dotfiles_git_config_query() {
    local marker="GUTS_GIT_STATUS_${BASHPID}_${RANDOM}_${RANDOM}:" last code
    local -a records=()
    DOTFILES_GIT_VALUES=()
    if ! mapfile -d '' -t records < <(
        if dotfiles_git_read config "$@" 2>/dev/null; then
            printf '%s0\0' "$marker"
        else
            printf '%s%s\0' "$marker" "$?"
        fi
    ); then
        return 2
    fi
    (( ${#records[@]} >= 1 )) || return 2
    last="${records[-1]}"
    [[ "$last" == "$marker"* ]] || return 2
    code="${last#"$marker"}"
    [[ "$code" =~ ^(0|[1-9][0-9]{0,2})$ ]] && (( code <= 255 )) || return 2
    DOTFILES_GIT_VALUES=("${records[@]:0:${#records[@]}-1}")
    return "$code"
}

dotfiles_git_key_read() {
    local file="$1" key="$2" entry pattern code
    local -a values=()
    DOTFILES_GIT_VALUES=()
    [[ -f "$file" ]] || return 0
    pattern="${key,,}"
    pattern="${pattern//./\\.}"
    if dotfiles_git_config_query --file "$file" --no-includes --null --get-regexp "^$pattern$"; then
        for entry in "${DOTFILES_GIT_VALUES[@]}"; do
            # Una clave implicita (sin '=') no se puede reproducir con
            # --add sin cambiar su representacion. No sobrescribirla.
            [[ "$entry" == *$'\n'* ]] || die "Valor implicito Git no recuperable con esta receta: $key"
            values+=("${entry#*$'\n'}")
        done
        DOTFILES_GIT_VALUES=("${values[@]}")
    else
        code=$?
        [[ "$code" == 1 && ${#DOTFILES_GIT_VALUES[@]} == 0 ]] ||
            die "No se pudo leer la clave Git $key."
    fi
}

dotfiles_git_values_hash() {
    local digest
    if (( $# )); then
        digest="$(printf '%s\0' "$@" | sha256sum)"
    else
        digest="$(printf '' | sha256sum)"
    fi
    printf '%s\n' "${digest%% *}"
}

# No cambiar archivos incluidos, otra ubicacion global, system/local/worktree
# ni command. Si hay otra definicion global de una clave, solicitar resolverla
# antes de escribir en un archivo que no controla ese valor.
dotfiles_git_key_scope() {
    local file="$1" key="$2" i code origin
    # Sin archivos globales no pueden existir definiciones globales ni
    # inclusiones; los otros ambitos quedan fuera del contrato.
    if [[ ! -e "$file" && ! -L "$file" && ! -e "$HOME/.gitconfig" && ! -L "$HOME/.gitconfig" &&
          ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/git/config" && ! -L "${XDG_CONFIG_HOME:-$HOME/.config}/git/config" ]]; then
        return 0
    fi
    if dotfiles_git_config_query --null --show-scope --show-origin --get-all "$key"; then
        (( ${#DOTFILES_GIT_VALUES[@]} % 3 == 0 )) || die "Respuesta Git invalida para $key."
        for ((i=0; i<${#DOTFILES_GIT_VALUES[@]}; i+=3)); do
            if [[ "${DOTFILES_GIT_VALUES[i]}" == global ]]; then
                origin="${DOTFILES_GIT_VALUES[i+1]}"
                [[ "$origin" == "file:$file" ]] ||
                    die "Clave Git $key definida en otro archivo global o incluido; revisa su alcance (no se modifico)."
            fi
        done
    else
        code=$?
        [[ "$code" == 1 && ${#DOTFILES_GIT_VALUES[@]} == 0 ]] || die "No se pudo determinar el alcance Git de $key."
    fi
}

# shellcheck disable=SC2120 # El preflight aislado también recibe un alcance explícito.
dotfiles_git_config_preflight() {
    local detail="${1:-0}" i key hash classification record
    dotfiles_git_config_file
    if [[ "$detail" == 1 ]]; then log "Git global gestionado: $DOTFILES_GIT_CONFIG_FILE"; fi
    for i in "${!DOTFILES_GIT_KEYS[@]}"; do
        key="${DOTFILES_GIT_KEYS[i]}"
        dotfiles_git_key_scope "$DOTFILES_GIT_CONFIG_FILE" "$key"
        dotfiles_git_key_read "$DOTFILES_GIT_CONFIG_FILE" "$key"
        record=""
        if dotfiles_backup_find git "$DOTFILES_GIT_CONFIG_FILE" "$key"; then
            hash="$(dotfiles_git_values_hash "${DOTFILES_GIT_VALUES[@]}")"
            record="$DOTFILES_BACKUP_ID"
            [[ "$DOTFILES_BACKUP_STATUS" == applied && "$hash" == "${DOTFILES_BACKUP[after]}" ]] ||
                die "Clave Git modificada despues de instalar o pendiente: $key (respaldo $record); no se sobrescribe."
        fi
        if (( ${#DOTFILES_GIT_VALUES[@]} == 1 )) && [[ "${DOTFILES_GIT_VALUES[0]}" == "${DOTFILES_GIT_TARGETS[i]}" ]]; then classification=compatible
        elif (( ${#DOTFILES_GIT_VALUES[@]} == 0 )); then classification=ausente
        elif (( ${#DOTFILES_GIT_VALUES[@]} > 1 )); then classification=multiple
        else classification=preexistente; fi
        if [[ "$detail" == 1 ]]; then
            log "Git $key: $classification (${#DOTFILES_GIT_VALUES[@]} valores); objetivo=${DOTFILES_GIT_TARGETS[i]}${record:+; respaldo $record}"
        fi
    done
}

dotfiles_git_config_apply() {
    local i key before after id current value
    dotfiles_backups_require_ready
    dotfiles_git_config_preflight
    for i in "${!DOTFILES_GIT_KEYS[@]}"; do
        key="${DOTFILES_GIT_KEYS[i]}"
        value="${DOTFILES_GIT_TARGETS[i]}"
        dotfiles_git_key_scope "$DOTFILES_GIT_CONFIG_FILE" "$key"
        dotfiles_git_key_read "$DOTFILES_GIT_CONFIG_FILE" "$key"
        before="$(dotfiles_git_values_hash "${DOTFILES_GIT_VALUES[@]}")"
        after="$(dotfiles_git_values_hash "$value")"
        if dotfiles_backup_find git "$DOTFILES_GIT_CONFIG_FILE" "$key"; then
            [[ "$DOTFILES_BACKUP_STATUS" == applied && "$before" == "${DOTFILES_BACKUP[after]}" ]] ||
                die "Clave Git modificada despues de instalar: $key (respaldo $DOTFILES_BACKUP_ID)."
        fi
        if [[ "$before" == "$after" ]]; then log "Git compatible: $key"; continue; fi
        dotfiles_backup_begin git "$key" "$DOTFILES_GIT_CONFIG_FILE" "" values "$before" "$after" "$value" "${DOTFILES_GIT_VALUES[@]}"
        id="$DOTFILES_BACKUP_ID"
        log "Git $key: cambio previsto, respaldo $id (solo la clave)."
        dotfiles_git_key_read "$DOTFILES_GIT_CONFIG_FILE" "$key"
        [[ "$(dotfiles_git_values_hash "${DOTFILES_GIT_VALUES[@]}")" == "$before" ]] ||
            die "Cambio concurrente en Git $key; recuperacion pendiente $id."
        mkdir -p -- "$(dirname -- "$DOTFILES_GIT_CONFIG_FILE")"
        (umask 077; command git config --file "$DOTFILES_GIT_CONFIG_FILE" --no-includes --replace-all -- "$key" "$value") ||
            die "No se pudo configurar Git $key; recuperacion pendiente $id."
        dotfiles_git_key_read "$DOTFILES_GIT_CONFIG_FILE" "$key"
        current="$(dotfiles_git_values_hash "${DOTFILES_GIT_VALUES[@]}")"
        [[ "$current" == "$after" ]] || die "Git $key no coincide con lo previsto; recuperacion pendiente $id."
        dotfiles_backup_status "$id" applied
    done
}

dotfiles_git_restore() {
    local id="$1" dry="$2" key file before after status source i count current prefix
    local -a saved=() observed=()
    dotfiles_backup_load "$id"
    [[ "${DOTFILES_BACKUP[kind]}" == git && "$DOTFILES_BACKUP_STATUS" != restored ]] ||
        die "El respaldo $id no corresponde a una clave Git recuperable."
    key="${DOTFILES_BACKUP[object]}"
    file="${DOTFILES_BACKUP[destination]}"
    before="${DOTFILES_BACKUP[before]}"
    after="${DOTFILES_BACKUP[after]}"
    source="${DOTFILES_BACKUP[source]}"
    status="$DOTFILES_BACKUP_STATUS"
    local found=0 values_file="$DOTFILES_BACKUP_DIR/values"
    for i in "${!DOTFILES_GIT_KEYS[@]}"; do
        if [[ "${DOTFILES_GIT_KEYS[i]}" == "$key" ]]; then found=1; fi
    done
    (( found )) || die "Clave Git fuera del inventario: $key"
    [[ -f "$values_file" && ! -L "$values_file" && -O "$values_file" &&
       "$(stat -c %a -- "$values_file")" == 600 ]] || die "Respaldo de valores Git invalido: $id"
    mapfile -d '' -t saved < "$values_file"
    [[ "$(dotfiles_git_values_hash "${saved[@]}")" == "$before" &&
       "$(dotfiles_git_values_hash "$source")" == "$after" ]] || die "Respaldo Git alterado: $id"
    dotfiles_links_validate_paths 0
    dotfiles_git_config_file
    [[ "$file" == "$DOTFILES_GIT_CONFIG_FILE" ]] || die "Cambio de ubicacion global Git; no se restaura $id."
    dotfiles_backup_find git "$file" "$key" && [[ "$DOTFILES_BACKUP_ID" == "$id" ]] ||
        die "El respaldo $id no es el ultimo registro activo de esa clave."
    dotfiles_git_key_scope "$file" "$key"
    dotfiles_git_key_read "$file" "$key"
    observed=("${DOTFILES_GIT_VALUES[@]}")
    current="$(dotfiles_git_values_hash "${observed[@]}")"
    if [[ "$status" != applied && "$current" == "$before" ]]; then
        log "Git $key: valores anteriores ya presentes; cerrar recuperacion $id."
        if [[ "$dry" == 0 ]]; then dotfiles_backup_status "$id" restored; fi
        return 0
    fi
    count=0
    if [[ "$current" != "$after" ]]; then
        # Una restauracion interrumpida solo se reanuda si lo observado es
        # un prefijo exacto de los valores anteriores. No tocar otros cambios.
        [[ "$status" == restoring && ${#observed[@]} -le ${#saved[@]} ]] ||
            die "Conflicto de restauracion Git $key (respaldo $id): valores modificados."
        count="${#observed[@]}"
        prefix="$(dotfiles_git_values_hash "${saved[@]:0:count}")"
        [[ "$current" == "$prefix" ]] || die "Conflicto de restauracion Git $key (respaldo $id)."
    fi
    log "Restauracion $id: Git $key en $file; ${#saved[@]} valores anteriores; el resto del archivo se conserva."
    if [[ "$dry" == 1 ]]; then
        for i in "${!saved[@]}"; do printf '[dotfiles] Valor anterior %s: %q\n' "$((i + 1))" "${saved[i]}"; done
    fi
    [[ "$dry" == 1 ]] && return 0
    dotfiles_backup_status "$id" restoring
    dotfiles_git_key_read "$file" "$key"
    [[ "$(dotfiles_git_values_hash "${DOTFILES_GIT_VALUES[@]}")" == "$current" ]] ||
        die "Cambio concurrente durante restauracion $id."
    if (( ${#saved[@]} == 0 )); then
        command git config --file "$file" --no-includes --unset-all -- "$key" ||
            die "No se pudo retirar Git $key; recuperacion pendiente $id."
    else
        if (( count == 0 )); then
            command git config --file "$file" --no-includes --replace-all -- "$key" "${saved[0]}" ||
                die "No se pudo restaurar Git $key; recuperacion pendiente $id."
            count=1
        fi
        for ((i=count; i<${#saved[@]}; i++)); do
            dotfiles_git_key_read "$file" "$key"
            [[ "$(dotfiles_git_values_hash "${DOTFILES_GIT_VALUES[@]}")" == "$(dotfiles_git_values_hash "${saved[@]:0:i}")" ]] ||
                die "Cambio concurrente durante restauracion $id."
            command git config --file "$file" --no-includes --add -- "$key" "${saved[i]}" ||
                die "No se pudo restaurar Git $key; recuperacion pendiente $id."
        done
    fi
    dotfiles_git_key_read "$file" "$key"
    [[ "$(dotfiles_git_values_hash "${DOTFILES_GIT_VALUES[@]}")" == "$before" ]] ||
        die "Restauracion Git incompleta: $id"
    dotfiles_backup_status "$id" restored
    log "Restaurado: Git $key (respaldo $id)."
}
