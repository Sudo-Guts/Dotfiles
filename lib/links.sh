#!/usr/bin/env bash

# Unico manifiesto de enlaces. El indice registra propiedad logica y
# conserva los respaldos hermanos existentes, sin seguir su contenido.
source "${DOTFILES_ROOT:?}/setup/manifest.sh"
source "$DOTFILES_ROOT/lib/backups.sh"

dotfiles_path_writable_dir() {
    local directory="$1"
    while [[ ! -e "$directory" && ! -L "$directory" ]]; do
        directory="$(dirname -- "$directory")"
    done
    [[ -d "$directory" && -w "$directory" && -x "$directory" ]] ||
        die "Directorio requerido no utilizable: $directory (para $1); revisa tipo y permisos."
}

dotfiles_path_owner() {
    local destination="$1" owner
    [[ -e "$destination" || -L "$destination" ]] || return 0
    owner="$(stat -c %u -- "$destination")" || die "No se pudo comprobar el propietario: $destination"
    [[ "$owner" == "$EUID" ]] ||
        die "Propietario incompatible: $destination (UID $owner, se esperaba $EUID); revisa el destino con Workstation."
}

# Canonicalizar sin seguir el ultimo componente ni padres simbolicos. HOME
# y XDG_CONFIG_HOME son los limites explicitamente declarados por el usuario.
dotfiles_checked_destination() {
    local path="$1" allow_data="${2:-0}" parent lexical destination root home config data
    [[ "$path" == /* && ! "$path" =~ [[:cntrl:]] ]] || die "Ruta de destino invalida: $path"
    home="$(realpath -ms -- "$HOME")" || die "HOME invalido."
    config="$(realpath -ms -- "${XDG_CONFIG_HOME:-$HOME/.config}")" || die "XDG_CONFIG_HOME invalido."
    data="$(realpath -ms -- "${XDG_DATA_HOME:-$HOME/.local/share}")" || die "XDG_DATA_HOME invalido."
    [[ "$HOME" == /* && "${XDG_CONFIG_HOME:-$HOME/.config}" == /* &&
       "$home" != / && "$config" != / ]] || die "HOME y XDG_CONFIG_HOME invalidos."
    lexical="$(realpath -ms -- "$(dirname -- "$path")")" || die "Padre invalido: $path"
    parent="$(realpath -m -- "$(dirname -- "$path")")" || die "Padre inaccesible: $path"
    [[ "$lexical" == "$parent" ]] || die "Padre simbolico inesperado: $path"
    destination="$(realpath -ms -- "$path")" || die "Ruta de destino invalida: $path"
    [[ "$allow_data" != 1 || ( "${XDG_DATA_HOME:-$HOME/.local/share}" == /* && "$data" != / ) ]] || die "XDG_DATA_HOME invalido."
    [[ "$destination" == "$home/"* || "$destination" == "$config/"* || ( "$allow_data" == 1 && "$destination" == "$data/"* ) ]] ||
        die "Destino fuera de HOME/XDG_CONFIG_HOME: $path"
    for root in "$home" "$config" "$DOTFILES_ROOT" "${DOTFILES_VALIDATE_LIVE_ROOT:-$DOTFILES_ROOT}" "$DOTFILES_STATE_DIR"; do
        if [[ "$destination" == "$root" || "$root" == "$destination/"* ]]; then
            die "Destino protegido: $path"
        fi
    done
    if [[ "$allow_data" == 1 && ( "$destination" == "$data" || "$data" == "$destination/"* ) ]]; then die "Destino XDG_DATA protegido: $path"; fi
    for root in "$DOTFILES_ROOT" "${DOTFILES_VALIDATE_LIVE_ROOT:-$DOTFILES_ROOT}" "$DOTFILES_STATE_DIR"; do
        [[ "$destination" != "$root/"* ]] || die "Destino protegido: $path"
    done
    printf '%s\n' "$destination"
}

# Lista separada: solo autoriza los activadores fijos de C4, no rutas del indice.
dotfiles_artifact_links_paths() {
    local module="$1" i dst other
    DOTFILES_ARTIFACT_EFFECTIVE=()
    dotfiles_links_validate_paths 0
    for i in "${!DOTFILES_ARTIFACT_NAMES[@]}"; do
        [[ "${DOTFILES_ARTIFACT_MODULES[i]}" == "$module" || "$module" == all ]] || continue
        dst="$(dotfiles_checked_destination "${DOTFILES_ARTIFACT_DESTINATIONS[i]}" 1)" || die "Destino de artefacto incompatible."
        for other in "${DOTFILES_LINK_EFFECTIVE[@]}" "${DOTFILES_ARTIFACT_EFFECTIVE[@]}"; do
            [[ "$dst" != "$other" && "$dst" != "$other/"* && "$other" != "$dst/"* ]] || die "Destino de artefacto superpuesto: $dst"
        done
        DOTFILES_ARTIFACT_EFFECTIVE[$i]="$dst"
    done
}

# Durante la validacion de una revision candidata verificar su origen en el
# archivo extraido, pero comparar los enlaces contra el arbol vivo.
dotfiles_link_source() {
    local source
    source="$(realpath -e -- "$1")" || die "Origen inexistente: $1"
    [[ "$source" == "$DOTFILES_ROOT/"* ]] || die "Origen fuera del repositorio: $1"
    printf '%s%s\n' "${DOTFILES_VALIDATE_LIVE_ROOT:-$DOTFILES_ROOT}" "${source#"$DOTFILES_ROOT"}"
}

dotfiles_link_matches() {
    local src="$1" dst="$2" source_real target_real
    [[ -L "$dst" ]] || return 1
    source_real="$(dotfiles_link_source "$src" 2>/dev/null)" || return 1
    target_real="$(readlink -f -- "$dst" 2>/dev/null)" || return 1
    [[ "$target_real" == "$source_real" ]]
}

# Comprobaciones de estructura para todas las operaciones, incluida restore.
dotfiles_links_validate_paths() {
    local i j src dst other count="${#DOTFILES_LINK_SOURCES[@]}" check_sources="${1:-1}"
    DOTFILES_LINK_EFFECTIVE=()
    (( count > 0 && count == ${#DOTFILES_LINK_DESTINATIONS[@]} &&
        count == ${#DOTFILES_LINK_NAMES[@]} )) || die "Manifiesto de enlaces incompleto."
    for i in "${!DOTFILES_LINK_SOURCES[@]}"; do
        # plan y doctor consultan en subshells condicionales: no depender
        # de errexit para propagar errores de las sustituciones de comando.
        dst="$(dotfiles_checked_destination "${DOTFILES_LINK_DESTINATIONS[i]}")" ||
            die "Destino de enlace incompatible: ${DOTFILES_LINK_DESTINATIONS[i]}"
        if [[ "$check_sources" == 1 ]]; then
            src="$(dotfiles_link_source "${DOTFILES_LINK_SOURCES[i]}")" ||
                die "Origen de enlace incompatible: ${DOTFILES_LINK_SOURCES[i]}"
            [[ "$src" != "$dst" && "$src" != "$dst/"* ]] || die "El destino contiene un origen gestionado: $dst"
        fi
        for j in "${!DOTFILES_LINK_EFFECTIVE[@]}"; do
            other="${DOTFILES_LINK_EFFECTIVE[j]}"
            [[ "$dst" != "$other" && "$dst" != "$other/"* && "$other" != "$dst/"* ]] ||
                die "Destinos de enlaces superpuestos: $dst"
        done
        DOTFILES_LINK_EFFECTIVE+=("$dst")
    done
}

dotfiles_link_classify() {
    local src="$1" dst="$2" fingerprint kind current_record=""
    kind="$(dotfiles_object_type "$dst")" || die "Tipo de destino de enlace no soportado: $dst"
    DOTFILES_LINK_CLASS="$kind"
    DOTFILES_LINK_RECORD=""
    if dotfiles_backup_find link "$dst"; then
        current_record="$DOTFILES_BACKUP_ID"
        DOTFILES_LINK_RECORD="$current_record"
        if [[ "$DOTFILES_BACKUP_STATUS" != applied ]]; then
            DOTFILES_LINK_CLASS=pendiente
            return 0
        fi
        if [[ "$kind" != absent ]]; then
            if [[ "$kind" != symlink ]] ||
               ! fingerprint="$(dotfiles_object_fingerprint_for "$dst" "${DOTFILES_BACKUP[after]}")" ||
               [[ "$fingerprint" != "${DOTFILES_BACKUP[after]}" ]]; then
                DOTFILES_LINK_CLASS=conflicto
            elif dotfiles_link_matches "$src" "$dst"; then
                DOTFILES_LINK_CLASS=administrado
            else
                DOTFILES_LINK_CLASS=actualizar
            fi
            return 0
        fi
        DOTFILES_LINK_CLASS=ausente-antes-administrado
        return 0
    fi
    if dotfiles_link_matches "$src" "$dst"; then
        DOTFILES_LINK_CLASS=compatible-sin-indice
    elif [[ "$kind" == symlink ]]; then
        if [[ -e "$dst" ]]; then DOTFILES_LINK_CLASS=enlace-ajeno
        else DOTFILES_LINK_CLASS=enlace-roto; fi
    fi
}

dotfiles_links_preflight() {
    local i dst
    dotfiles_links_validate_paths
    dotfiles_backups_require_ready
    dotfiles_retired_links 1 || die "No se pueden retirar los activadores históricos."
    for i in "${!DOTFILES_LINK_EFFECTIVE[@]}"; do
        dst="${DOTFILES_LINK_EFFECTIVE[i]}"
        dotfiles_path_owner "$dst"
        dotfiles_link_classify "${DOTFILES_LINK_SOURCES[i]}" "$dst"
        case "$DOTFILES_LINK_CLASS" in
            conflicto) die "Destino modificado despues de instalar: $dst (respaldo $DOTFILES_LINK_RECORD). Inspecciona y conserva el cambio antes de recuperar." ;;
            pendiente) die "Destino con recuperacion pendiente: $dst (respaldo $DOTFILES_LINK_RECORD)." ;;
            administrado|compatible-sin-indice) ;;
            *) dotfiles_path_writable_dir "$(dirname -- "$dst")" ;;
        esac
    done
}

# Los respaldos anteriores a C3 conservan su ubicacion. Una preparacion que
# fallo antes de publicar el indice tambien puede dejar un directorio
# privado. No atribuirles propiedad ni restaurarlos por heuristica.
dotfiles_links_unindexed_report() {
    local ids id dst directory
    local -A indexed=()
    dotfiles_links_validate_paths 0
    ids="$(dotfiles_backup_ids)" || die "No se pudo leer el indice de respaldos."
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        dotfiles_backup_load "$id"
        if [[ "${DOTFILES_BACKUP[kind]}" == link ]]; then indexed["${DOTFILES_BACKUP[backup]}"]=1; fi
    done <<< "$ids"
    for dst in "${DOTFILES_LINK_EFFECTIVE[@]}"; do
        for directory in "$dst".backup.??????; do
            [[ -d "$directory" && ! -L "$directory" ]] || continue
            if [[ ! ${indexed[$directory/original]+yes} ]]; then
                log "Respaldo hermano sin indice: $directory (anterior a C3 o preparacion interrumpida; no se restaura automaticamente)."
            fi
        done
    done
}

# El respaldo debe ser hermano del destino y privado; nunca seguir una ruta
# arbitraria leida del indice.
dotfiles_link_backup_path() {
    local dst="$1" backup="$2" directory suffix
    directory="$(dirname -- "$backup")"
    suffix="${directory#"$dst".backup.}"
    [[ "$backup" == "$directory/original" && "$directory" == "$dst".backup.* &&
       "$suffix" =~ ^[a-zA-Z0-9]{6}$ ]] || die "Ruta de respaldo fuera del contrato: $backup"
    [[ "$(realpath -m -- "$directory")" == "$directory" &&
       -d "$directory" && ! -L "$directory" && -O "$directory" &&
       "$(stat -c %a -- "$directory")" == 700 ]] ||
        die "Directorio de respaldo invalido: $directory"
}

# mv -n puede devolver 0 aunque no mueva nada. Exigir desaparicion de la
# fuente y verificar la huella en el destino; no reemplazar un objeto nuevo.
dotfiles_move_object() {
    local from="$1" to="$2" expected="$3" actual parent from_dev to_dev
    for parent in "$(dirname -- "$from")" "$(dirname -- "$to")"; do
        [[ "$(realpath -m -- "$parent")" == "$(realpath -ms -- "$parent")" ]] || return 1
    done
    from_dev="$(stat -c %d -- "$from")" || return 1
    to_dev="$(stat -c %d -- "$(dirname -- "$to")")" || return 1
    [[ "$from_dev" == "$to_dev" ]] || return 1
    actual="$(dotfiles_object_fingerprint_for "$from" "$expected")" || return 1
    [[ "$actual" == "$expected" && ! -e "$to" && ! -L "$to" ]] || return 1
    mv -nT -- "$from" "$to" || return 1
    [[ ! -e "$from" && ! -L "$from" ]] || return 1
    [[ "$(dotfiles_object_fingerprint_for "$to" "$expected")" == "$expected" ]]
}

# Destinos históricos admitidos solo para recuperación. No son activadores.
dotfiles_retired_link_destinations() {
    local config="${XDG_CONFIG_HOME:-$HOME/.config}"
    DOTFILES_RETIRED_NAMES=(tmux fastfetch artifact-fastfetch-bin artifact-fastfetch-active)
    DOTFILES_RETIRED_DESTINATIONS=(
        "$config/tmux/tmux.conf"
        "$config/fastfetch/config.jsonc"
        "$HOME/.local/bin/fastfetch"
        "$DOTFILES_ARTIFACT_ROOT/fastfetch/active"
    )
}

# Reusar el diario C3: el enlace anterior queda en replaced y, si hay
# original, se devuelve a su sitio. Una ruta sin registro se deja intacta.
dotfiles_retired_links() {
    local dry="$1" i dst object
    dotfiles_retired_link_destinations
    for i in "${!DOTFILES_RETIRED_NAMES[@]}"; do
        dst="$(realpath -ms -- "${DOTFILES_RETIRED_DESTINATIONS[i]}")" || die "Ruta histórica inválida."
        object="${DOTFILES_RETIRED_NAMES[i]}"
        while dotfiles_backup_find link "$dst"; do
            [[ "${DOTFILES_BACKUP[object]}" == "$object" ]] ||
                die "El registro histórico no corresponde a $dst."
            dotfiles_link_restore "$DOTFILES_BACKUP_ID" "$dry" || return 1
            if [[ "$dry" == 1 ]]; then break; fi
        done
    done
}

dotfiles_link_record_destination() {
    local id="$1" dst="$2" object="$3" found=0 i
    dotfiles_links_validate_paths 0
    for i in "${!DOTFILES_LINK_EFFECTIVE[@]}"; do
        if [[ "${DOTFILES_LINK_EFFECTIVE[i]}" == "$dst" && "${DOTFILES_LINK_NAMES[i]}" == "$object" ]]; then found=1; fi
    done
    if [[ "$object" == artifact-* ]]; then
        dotfiles_artifact_links_paths all
        for i in "${!DOTFILES_ARTIFACT_EFFECTIVE[@]}"; do
            if [[ "${DOTFILES_ARTIFACT_EFFECTIVE[i]}" == "$dst" && "${DOTFILES_ARTIFACT_NAMES[i]}" == "$object" ]]; then found=1; fi
        done
    fi
    if (( ! found )); then
        local retired
        dotfiles_retired_link_destinations
        for i in "${!DOTFILES_RETIRED_NAMES[@]}"; do
            [[ "${DOTFILES_RETIRED_NAMES[i]}" == "$object" ]] || continue
            retired="$(dotfiles_checked_destination "${DOTFILES_RETIRED_DESTINATIONS[i]}")" ||
                die "Destino histórico incompatible."
            if [[ "$retired" == "$dst" ]]; then found=1; fi
        done
    fi
    (( found )) || die "El destino del respaldo $id ya no pertenece al manifiesto efectivo."
}

dotfiles_link_restore() {
    local id="$1" dry="$2" dst backup before after status object
    local current current_before saved displaced old
    dotfiles_backup_load "$id"
    dst="${DOTFILES_BACKUP[destination]}"
    backup="${DOTFILES_BACKUP[backup]}"
    before="${DOTFILES_BACKUP[before]}"
    after="${DOTFILES_BACKUP[after]}"
    object="${DOTFILES_BACKUP[object]}"
    status="$DOTFILES_BACKUP_STATUS"
    [[ "${DOTFILES_BACKUP[kind]}" == link && "$status" != restored ]] ||
        die "El respaldo $id no corresponde a un enlace recuperable."
    dotfiles_link_record_destination "$id" "$dst" "$object"
    dotfiles_backup_find link "$dst" && [[ "$DOTFILES_BACKUP_ID" == "$id" ]] ||
        die "El respaldo $id no es el ultimo registro activo de ese destino."
    dotfiles_link_backup_path "$dst" "$backup"
    dotfiles_path_writable_dir "$(dirname -- "$dst")"
    dotfiles_path_owner "$dst"
    displaced="$(dirname -- "$backup")/replaced"
    current="$(dotfiles_object_fingerprint_for "$dst" "$after")" || die "No se pudo verificar el destino $dst."
    current_before="$(dotfiles_object_fingerprint_for "$dst" "$before")" || die "No se pudo verificar el destino $dst."
    saved="$(dotfiles_object_fingerprint_for "$backup" "$before")" || die "No se pudo verificar $backup."
    old="$(dotfiles_object_fingerprint_for "$displaced" "$after")" || die "No se pudo verificar $displaced."
    # Antes del primer mv, o despues de restaurar y antes de marcar el indice.
    if [[ "$status" != applied && "$current_before" == "$before" && "$saved" == absent ]]; then
        log "Respaldo $id: el objeto anterior ya esta en $dst; solo cerrar recuperacion."
        if [[ "$dry" == 0 ]]; then dotfiles_backup_status "$id" restored; fi
        return 0
    fi
    [[ "$saved" == "$before" ]] || die "Respaldo alterado o ausente: $backup (id $id)."
    if [[ "$current" == "$after" && "$old" == absent ]]; then
        log "Restauracion $id: conservar enlace actual en $displaced."
    elif [[ "$current" == absent && "$status" != applied &&
            ( "$old" == absent || "$old" == "$after" ) ]]; then
        log "Restauracion $id: destino ausente durante una operacion incompleta."
    else
        die "Conflicto de restauracion $id: el destino cambio despues de la operacion; no se sobrescribe."
    fi
    log "Restauracion $id: $dst <- $backup (tipo anterior: ${DOTFILES_BACKUP[type]})."
    [[ "$dry" == 1 ]] && return 0
    dotfiles_backup_status "$id" restoring
    if [[ "$current" == "$after" ]]; then
        dotfiles_move_object "$dst" "$displaced" "$after" ||
            die "No se pudo conservar el enlace actual; recuperacion pendiente $id."
    fi
    if [[ "$before" != absent ]]; then
        dotfiles_move_object "$backup" "$dst" "$before" ||
            die "No se pudo restaurar $dst; respaldo conservado en $backup (id $id)."
    else
        [[ ! -e "$dst" && ! -L "$dst" ]] || die "Aparecio un objeto en $dst; recuperacion pendiente $id."
    fi
    dotfiles_backup_status "$id" restored
    log "Restaurado: $dst (respaldo $id)."
}

dotfiles_link_publish() {
        local object="$1" src="$2" dst="$3" classification="$4" data="${5:-0}"
        local directory backup before after kind id
        dotfiles_checked_destination "$dst" "$data" >/dev/null
        dotfiles_path_owner "$dst"
        dotfiles_path_writable_dir "$(dirname -- "$dst")"
        kind="$(dotfiles_object_type "$dst")" || die "Tipo de destino invalido: $dst"
        before="$(dotfiles_object_fingerprint "$dst")" || die "No se pudo verificar el objeto anterior: $dst"
        if [[ "$classification" == artifact && "$kind" != absent ]]; then
            dotfiles_backup_find link "$dst" &&
                [[ "${DOTFILES_BACKUP[object]}" == "$object" && "$DOTFILES_BACKUP_STATUS" == applied &&
                   "$(dotfiles_object_fingerprint_for "$dst" "${DOTFILES_BACKUP[after]}")" == "${DOTFILES_BACKUP[after]}" ]] || die "Destino de artefacto ajeno o modificado: $dst"
        fi
        mkdir -p -- "$(dirname -- "$dst")" || die "No se puede crear el padre de $dst"
        directory="$(umask 077; mktemp -d -- "$dst.backup.XXXXXX")" || die "No se puede preparar el respaldo de $dst"
        backup="$directory/original"
        # Crear primero el enlace privado: su identidad queda registrada antes
        # de mover el original. Un fallo de ln deja el destino intacto.
        if ! ln -sT -- "$src" "$directory/next"; then
            rmdir -- "$directory" || true
            die "No se pudo preparar el enlace: $dst; se conserva el original."
        fi
        after="$(dotfiles_object_fingerprint "$directory/next")" || die "No se pudo verificar el enlace preparado: $dst"
        dotfiles_backup_begin link "$object" "$dst" "$backup" "$kind" "$before" "$after" "$src"
        id="$DOTFILES_BACKUP_ID"
        log "Destino $classification: $dst; respaldo $id previsto en $backup."
        if [[ "$kind" != absent ]] && ! dotfiles_move_object "$dst" "$backup" "$before"; then
            die "No se pudo respaldar $dst; revisa respaldo $id antes de reintentar."
        fi
        if ! dotfiles_move_object "$directory/next" "$dst" "$after"; then
            # Restaurar solo si sigue ausente y el respaldo coincide. Ante
            # un cambio concurrente, no tocarlo y conservar la evidencia.
            if [[ ! -e "$dst" && ! -L "$dst" ]]; then
                (dotfiles_link_restore "$id" 0) || true
            fi
            die "No se pudo crear el enlace: $dst; inspecciona respaldo $id."
        fi
        dotfiles_backup_status "$id" applied
        log "Enlace creado: $dst → $src (respaldo $id)"
}

dotfiles_links_apply() {
    local i src dst
    dotfiles_links_preflight
    dotfiles_retired_links 0 || die "No se pudieron retirar los activadores históricos."
    for i in "${!DOTFILES_LINK_EFFECTIVE[@]}"; do
        dst="${DOTFILES_LINK_EFFECTIVE[i]}"
        src="$(dotfiles_link_source "${DOTFILES_LINK_SOURCES[i]}")"
        dotfiles_link_classify "${DOTFILES_LINK_SOURCES[i]}" "$dst"
        case "$DOTFILES_LINK_CLASS" in
            administrado|compatible-sin-indice) log "Enlace correcto: $dst ($DOTFILES_LINK_CLASS)"; continue ;;
            conflicto|pendiente) die "Destino en conflicto o pendiente: $dst" ;;
        esac
        dotfiles_link_publish "${DOTFILES_LINK_NAMES[i]}" "$src" "$dst" "$DOTFILES_LINK_CLASS"
    done
}

dotfiles_links_check() {
    local i src dst
    DOTFILES_LINK_FAILURES=0
    for i in "${!DOTFILES_LINK_SOURCES[@]}"; do
        src="${DOTFILES_LINK_SOURCES[i]}"
        dst="${DOTFILES_LINK_DESTINATIONS[i]}"
        if dotfiles_link_matches "$src" "$dst"; then
            log "OK enlace $dst"
        else
            log "FALTA enlace $dst → $src"
            DOTFILES_LINK_FAILURES=$((DOTFILES_LINK_FAILURES + 1))
        fi
    done
    (( DOTFILES_LINK_FAILURES == 0 ))
}
