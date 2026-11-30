#!/usr/bin/env bash
# Indice de respaldos C3. Datos locales, sin source/eval ni otro estado de
# instalacion. Un registro por objeto, publicado antes de cambiar el destino.

dotfiles_backup_root() {
    DOTFILES_BACKUPS_DIR="$DOTFILES_STATE_DIR/backups"
    if [[ -e "$DOTFILES_BACKUPS_DIR" || -L "$DOTFILES_BACKUPS_DIR" ]]; then
        [[ ! -L "$DOTFILES_BACKUPS_DIR" && -d "$DOTFILES_BACKUPS_DIR" &&
           -O "$DOTFILES_BACKUPS_DIR" && "$(stat -c %a -- "$DOTFILES_BACKUPS_DIR")" == 700 ]] ||
            die "Indice de respaldos invalido o no privado: $DOTFILES_BACKUPS_DIR"
    fi
}

dotfiles_backup_ids() {
    local path id LC_ALL=C
    dotfiles_backup_root
    if [[ -d "$DOTFILES_BACKUPS_DIR" ]]; then
        for path in "$DOTFILES_BACKUPS_DIR"/[0-9]*; do
            [[ -e "$path" || -L "$path" ]] || continue
            id="${path##*/}"
            [[ "$id" =~ ^[0-9]{12}$ ]] || die "Identificador de respaldo invalido: $id"
            printf '%s\n' "$id"
        done
    fi
}

# El indice nunca se ejecuta como codigo; valores de Git con saltos de linea
# se guardan por separado, delimitados por NUL, no en estos metadatos.
dotfiles_backup_load() {
    local id="$1" key value modes
    local -a statuses=()
    dotfiles_backup_root
    [[ "$id" =~ ^[0-9]{12}$ ]] || die "Identificador de respaldo invalido: $id"
    DOTFILES_BACKUP_DIR="$DOTFILES_BACKUPS_DIR/$id"
    [[ -d "$DOTFILES_BACKUP_DIR" && ! -L "$DOTFILES_BACKUP_DIR" &&
       -O "$DOTFILES_BACKUP_DIR" ]] ||
        die "Registro de respaldo invalido: $id"
    local file
    for file in meta status; do
        [[ -f "$DOTFILES_BACKUP_DIR/$file" && ! -L "$DOTFILES_BACKUP_DIR/$file" &&
           -O "$DOTFILES_BACKUP_DIR/$file" ]] ||
            die "Metadatos de respaldo invalidos: $id/$file"
    done
    modes="$(stat -c %a -- "$DOTFILES_BACKUP_DIR" "$DOTFILES_BACKUP_DIR/meta" "$DOTFILES_BACKUP_DIR/status")"
    [[ "$modes" == $'700\n600\n600' ]] || die "Permisos de respaldo incompatibles: $id"
    for file in meta status; do
        if IFS= read -r -d '' _ < "$DOTFILES_BACKUP_DIR/$file"; then
            die "Metadatos de respaldo con byte NUL: $id/$file"
        fi
    done
    declare -gA DOTFILES_BACKUP=()
    while IFS='=' read -r key value || [[ -n "$key" ]]; do
        case "$key" in
            schema|kind|operation|date|commit|previous|object|destination|backup|type|before|after|source) ;;
            *) die "Campo de respaldo invalido: $id" ;;
        esac
        [[ ! ${DOTFILES_BACKUP[$key]+yes} && ! "$value" =~ [[:cntrl:]] ]] ||
            die "Metadatos de respaldo invalidos: $id"
        DOTFILES_BACKUP[$key]="$value"
    done < "$DOTFILES_BACKUP_DIR/meta"
    (( ${#DOTFILES_BACKUP[@]} == 13 )) && [[ "${DOTFILES_BACKUP[schema]}" == 1 ]] ||
        die "Registro de respaldo incompleto: $id"
    case "${DOTFILES_BACKUP[kind]}" in link|git|revision) ;; *) die "Tipo de respaldo invalido: $id" ;; esac
    case "${DOTFILES_BACKUP[operation]}" in link|install|update) ;; *) die "Operacion de respaldo invalida: $id" ;; esac
    mapfile -t statuses < "$DOTFILES_BACKUP_DIR/status" || die "Estado de respaldo ilegible: $id"
    (( ${#statuses[@]} == 1 )) || die "Estado de respaldo invalido: $id"
    DOTFILES_BACKUP_STATUS="${statuses[0]}"
    case "${DOTFILES_BACKUP[kind]}:$DOTFILES_BACKUP_STATUS" in
        link:prepared|link:applied|link:restoring|link:restored|git:prepared|git:applied|git:restoring|git:restored|revision:prepared|revision:advanced|revision:completed|revision:reconciled) ;;
        *) die "Estado de respaldo invalido: $id" ;;
    esac
    [[ "${DOTFILES_BACKUP[destination]}" == /* && -n "${DOTFILES_BACKUP[object]}" ]] ||
        die "Destino de respaldo invalido: $id"
    case "${DOTFILES_BACKUP[kind]}" in
        link)
            [[ "${DOTFILES_BACKUP[backup]}" == /* && "${DOTFILES_BACKUP[source]}" == /* &&
               "${DOTFILES_BACKUP[after]}" =~ ^(v2:)?[0-9a-f]{64}$ &&
               ( "${DOTFILES_BACKUP[before]}" == absent || "${DOTFILES_BACKUP[before]}" =~ ^(v2:)?[0-9a-f]{64}$ ) ]] ||
                die "Huellas o rutas de enlace invalidas: $id" ;;
        git)
            [[ "${DOTFILES_BACKUP[backup]}" == values && "${DOTFILES_BACKUP[type]}" == values &&
               "${DOTFILES_BACKUP[before]}" =~ ^[0-9a-f]{64}$ && "${DOTFILES_BACKUP[after]}" =~ ^[0-9a-f]{64}$ ]] ||
                die "Huellas Git invalidas: $id" ;;
        revision)
            [[ "${DOTFILES_BACKUP[before]}" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ &&
               "${DOTFILES_BACKUP[after]}" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] ||
                die "Revision de respaldo invalida: $id" ;;
    esac
    DOTFILES_BACKUP_ID="$id"
}

# Se ejecuta bajo el mismo flock que install/update/link/restore.
# La numeracion creciente evita depender del reloj para ordenar respaldos.
dotfiles_backup_begin() {
    local kind="$1" object="$2" destination="$3" backup="$4" type="$5" before="$6" after="$7" source="$8"
    shift 8
    local id highest=0 ids temporary field date
    if [[ "$kind" == git ]]; then backup=values; fi
    dotfiles_backup_root
    for field in "$kind" "$object" "$destination" "$backup" "$type" "$before" "$after" "$source" \
        "${DOTFILES_OPERATION:-link}" "${DOTFILES_OPERATION_COMMIT:-}" "${DOTFILES_OPERATION_PREVIOUS:-}"; do
        [[ ! "$field" =~ [[:cntrl:]] ]] || die "Campo de respaldo con caracteres de control."
    done
    if [[ ! -d "$DOTFILES_BACKUPS_DIR" ]]; then
        (umask 077; mkdir -m 700 -- "$DOTFILES_BACKUPS_DIR") || die "No se pudo crear el indice de respaldos."
    fi
    ids="$(dotfiles_backup_ids)" || die "No se pudo leer el indice de respaldos."
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        highest=$((10#$id))
    done <<< "$ids"
    printf -v id '%012d' "$((highest + 1))"
    [[ "$id" =~ ^[0-9]{12}$ ]] || die "Indice de respaldos agotado."
    temporary="$(umask 077; mktemp -d -- "$DOTFILES_BACKUPS_DIR/.new.XXXXXX")" ||
        die "No se pudo preparar un registro de respaldo."
    date="$(date -u +%FT%TZ)"
    (
        umask 077
        printf 'schema=1\nkind=%s\noperation=%s\ndate=%s\ncommit=%s\nprevious=%s\nobject=%s\ndestination=%s\nbackup=%s\ntype=%s\nbefore=%s\nafter=%s\nsource=%s\n' \
            "$kind" "${DOTFILES_OPERATION:-link}" "$date" "${DOTFILES_OPERATION_COMMIT:-}" \
            "${DOTFILES_OPERATION_PREVIOUS:-}" "$object" "$destination" "$backup" "$type" "$before" "$after" "$source" > "$temporary/meta" &&
        printf 'prepared\n' > "$temporary/status" &&
        if [[ "$kind" == git ]]; then
            : > "$temporary/values" &&
            if (( $# )); then printf '%s\0' "$@" > "$temporary/values"; fi
        fi
    ) || die "No se pudo registrar el respaldo; no se modificara el destino."
    [[ ! -e "$DOTFILES_BACKUPS_DIR/$id" ]] || die "Identificador de respaldo en uso."
    mv -nT -- "$temporary" "$DOTFILES_BACKUPS_DIR/$id" ||
        die "No se pudo publicar el respaldo; no se modificara el destino."
    [[ ! -e "$temporary" ]] || die "No se publico el registro de respaldo."
    dotfiles_backup_load "$id"
}

dotfiles_backup_status() {
    local id="$1" status="$2" temporary
    dotfiles_backup_load "$id"
    temporary="$(umask 077; mktemp -- "$DOTFILES_BACKUP_DIR/.status.XXXXXX")"
    printf '%s\n' "$status" > "$temporary" &&
        mv -fT -- "$temporary" "$DOTFILES_BACKUP_DIR/status" ||
        die "No se pudo actualizar el respaldo $id; se conserva su evidencia."
    DOTFILES_BACKUP_STATUS="$status"
}

# Ultimo registro activo para un destino (y clave en el caso Git). Los
# respaldos restaurados permanecen en el indice, pero liberan la propiedad.
dotfiles_backup_find() {
    local kind="$1" destination="$2" object="${3:-}" ids id i key value found_kind found_dest found_object status path
    local -a entries=()
    dotfiles_backup_root
    ids="$(dotfiles_backup_ids)" || die "No se pudo leer el indice de respaldos."
    [[ -n "$ids" ]] || return 1
    mapfile -t entries <<< "$ids"
    # La validacion completa se aplica al registro encontrado y al revisar
    # pendientes. No ejecutar stat/git repetidamente para registros ajenos.
    for ((i=${#entries[@]}-1; i>=0; i--)); do
        id="${entries[i]}"
        path="$DOTFILES_BACKUPS_DIR/$id"
        [[ -d "$path" && ! -L "$path" && -O "$path" &&
           -f "$path/meta" && ! -L "$path/meta" && -O "$path/meta" &&
           -f "$path/status" && ! -L "$path/status" && -O "$path/status" ]] ||
            die "Registro de respaldo invalido: $id"
        found_kind=""; found_dest=""; found_object=""
        while IFS='=' read -r key value; do
            case "$key" in kind) found_kind="$value" ;; destination) found_dest="$value" ;; object) found_object="$value" ;; esac
        done < "$path/meta"
        IFS= read -r status < "$path/status" || die "Estado de respaldo ilegible: $id"
        if [[ "$found_kind" == "$kind" && "$found_dest" == "$destination" &&
              ( "$kind" != git || "$found_object" == "$object" ) && "$status" != restored ]]; then
            dotfiles_backup_load "$id"
            return 0
        fi
    done
    return 1
}

dotfiles_backups_pending() {
    local ids id pending=0
    ids="$(dotfiles_backup_ids)" || die "No se pudo leer el indice de respaldos."
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        dotfiles_backup_load "$id"
        if [[ "${DOTFILES_BACKUP[kind]}" != revision &&
              ( "$DOTFILES_BACKUP_STATUS" == prepared || "$DOTFILES_BACKUP_STATUS" == restoring ) ]]; then
            log "Recuperacion pendiente: $id (${DOTFILES_BACKUP[object]}); usa dotfiles restore $id --dry-run."
            pending=1
        fi
    done <<< "$ids"
    return "$pending"
}

dotfiles_backups_report() {
    local ids id
    ids="$(dotfiles_backup_ids)" || die "No se pudo leer el indice de respaldos."
    if [[ -z "$ids" ]]; then log "Sin respaldos indexados de C3."; fi
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        dotfiles_backup_load "$id"
        log "Respaldo $id: ${DOTFILES_BACKUP[kind]} ${DOTFILES_BACKUP[object]} ($DOTFILES_BACKUP_STATUS); commit=${DOTFILES_BACKUP[commit]:-desconocido}"
        if [[ "${DOTFILES_BACKUP[kind]}" == revision ]]; then
            log "Revision $id: HEAD anterior=${DOTFILES_BACKUP[before]}; candidato=${DOTFILES_BACKUP[after]}; aplicado anterior=${DOTFILES_BACKUP[previous]:-ninguno}"
        fi
    done <<< "$ids"
}

dotfiles_backup_inspect() {
    dotfiles_backup_load "$1"
    log "Respaldo $DOTFILES_BACKUP_ID ($DOTFILES_BACKUP_STATUS)"
    cat -- "$DOTFILES_BACKUP_DIR/meta"
    if [[ "${DOTFILES_BACKUP[kind]}" == git ]]; then
        log "Valores anteriores de la clave guardados en $DOTFILES_BACKUP_DIR/values (NUL, privado)."
    fi
}

dotfiles_backups_require_ready() {
    dotfiles_backups_pending || die "Hay respaldos pendientes de recuperar; no se modificaran destinos."
}

# install.state sigue siendo la autoridad de lo aplicado. Un registro de
# avance no bloquea un reintento; solo se cierra despues de doctor exitoso.
dotfiles_backups_finish_revision() {
    local head="$1" ids id target
    ids="$(dotfiles_backup_ids)" || die "No se pudo leer el indice de respaldos."
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        dotfiles_backup_load "$id"
        [[ "${DOTFILES_BACKUP[kind]}" == revision && ( "$DOTFILES_BACKUP_STATUS" == prepared || "$DOTFILES_BACKUP_STATUS" == advanced ) ]] || continue
        target="${DOTFILES_BACKUP[after]}"
        [[ "$target" =~ ^[[:xdigit:]]{40}$ || "$target" =~ ^[[:xdigit:]]{64}$ ]] ||
            die "Revision invalida en respaldo $id."
        if [[ "$target" == "$head" ]]; then
            dotfiles_backup_status "$id" completed
        elif dotfiles_git_read merge-base --is-ancestor "$target" "$head"; then
            dotfiles_backup_status "$id" reconciled
        fi
    done <<< "$ids"
}

# Huella independiente del nombre del objeto, sin seguir enlaces simbolicos.
# Se combina identidad y metadatos del objeto raiz con el contenido tar. No
# pretende ser un respaldo de ACL/xattrs ni de un sistema de archivos entero.
dotfiles_object_type() {
    if [[ -L "$1" ]]; then printf 'symlink\n'
    elif [[ -f "$1" ]]; then printf 'file\n'
    elif [[ -d "$1" ]]; then printf 'directory\n'
    elif [[ ! -e "$1" ]]; then printf 'absent\n'
    else return 1
    fi
}

# v1 sin prefijo: formato historico exacto. v2: omitir exclusivamente %d
# (volatil en Btrfs), conservar %i:%f:%u:%g:%y y el mismo tar/readlink.
# Calcular las alternativas con una sola lectura del contenido del tar.
# El dispositivo historico solo es argumento de la migracion explicita.
dotfiles_object_fingerprints() {
    local path="$1" historical="${2:-}" kind metadata stable content="" v1 v2 prior="-"
    [[ -z "$historical" || "$historical" =~ ^(0|[1-9][0-9]{0,19})$ ]] || return 1
    kind="$(dotfiles_object_type "$path")" || return 1
    if [[ "$kind" == absent ]]; then printf 'absent absent absent\n'; return 0; fi
    if [[ "$kind" == directory ]]; then
        local special
        special="$(find "$path" ! -type f ! -type d ! -type l -print -quit)" || return 1
        [[ -z "$special" ]] || return 1
    fi
    metadata="$(LC_ALL=C TZ=UTC stat -c '%d:%i:%f:%u:%g:%y' -- "$path")" || return 1
    stable="${metadata#*:}"
    if [[ "$kind" != symlink ]]; then
        content="$(LC_ALL=C tar --sort=name --format=gnu --numeric-owner \
            --transform='flags=rh;s|^[^/]*|object|' -cf - -C "$(dirname -- "$path")" -- "$(basename -- "$path")" | sha256sum)" || return 1
        content="${content%% *}"
    fi
    v2="$(dotfiles_object_digest "$path" "$kind" "dotfiles-object-v2:$stable" "$content")" || return 1
    v1="$(dotfiles_object_digest "$path" "$kind" "$metadata" "$content")" || return 1
    if [[ -n "$historical" ]]; then
        prior="$(dotfiles_object_digest "$path" "$kind" "$historical:$stable" "$content")" || return 1
    fi
    [[ "$(LC_ALL=C TZ=UTC stat -c '%d:%i:%f:%u:%g:%y' -- "$path")" == "$metadata" ]] || return 1
    printf 'v2:%s %s %s\n' "$v2" "$v1" "$prior"
}

dotfiles_object_digest() {
    local path="$1" kind="$2" metadata="$3" content="$4" digest
    if [[ "$kind" == symlink ]]; then
        digest="$( { printf '%s\0' "$metadata"; readlink -z -- "$path"; } | sha256sum)" || return 1
    else
        digest="$(printf '%s\n%s\n' "$metadata" "$content" | sha256sum)" || return 1
    fi
    printf '%s\n' "${digest%% *}"
}

dotfiles_object_fingerprint() {
    local result
    result="$(dotfiles_object_fingerprints "$1")" || return 1
    printf '%s\n' "${result%% *}"
}

# Lectura compatible, sin intentar dispositivos historicos en doctor/restore.
dotfiles_object_fingerprint_for() {
    local path="$1" expected="$2" result v2 v1
    [[ "$expected" == absent || "$expected" =~ ^(v2:)?[0-9a-f]{64}$ ]] || return 1
    result="$(dotfiles_object_fingerprints "$path")" || return 1
    read -r v2 v1 _ <<< "$result"
    if [[ "$expected" =~ ^[a-f0-9]{64}$ ]]; then printf '%s\n' "$v1"
    else printf '%s\n' "$v2"; fi
}
