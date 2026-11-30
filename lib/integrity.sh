#!/usr/bin/env bash
# A5.6: convertir exclusivamente huellas demostradas. No instala ni ejecuta
# payloads; doctor completo solo se solicita al confirmar la revision aplicada.

dotfiles_integrity_match() {
    local path="$1" expected="$2" source="${3:-}" result v2 v1 prior
    if [[ ! ${INTEGRITY_FPS[$path]+yes} ]]; then
        result="$(dotfiles_object_fingerprints "$path" "$INTEGRITY_DEVICE")" ||
            die "Objeto ilegible durante migracion: $path"
        INTEGRITY_FPS[$path]="$result"
    fi
    read -r v2 v1 prior <<< "${INTEGRITY_FPS[$path]}"
    [[ "$expected" == "$v2" || "$expected" == "$v1" || "$expected" == "$prior" ]] || return 1
    if [[ -n "$source" ]]; then
        [[ -L "$path" && "$(readlink -- "$path")" == "$source" ]] || return 1
    fi
    INTEGRITY_MATCH="$v2"
    INTEGRITY_MATCH_PATH="$path"
}

dotfiles_integrity_expect() {
    dotfiles_integrity_match "$@" || die "Huella original no coincide: $1 (no se modifica)."
}

# Buscar historial exclusivamente entre los objetos de un mismo destino,
# previamente autorizados por manifiesto y directorios privados C3.
dotfiles_integrity_history() {
    local dst="$1" expected="$2" source="${3:-}" id path
    if dotfiles_integrity_match "$dst" "$expected" "$source"; then return 0; fi
    for id in ${INTEGRITY_GROUP[$dst]}; do
        for path in "${INTEGRITY_BACKUP[$id]}" "${INTEGRITY_BACKUP[$id]%/*}/replaced" "${INTEGRITY_BACKUP[$id]%/*}/next"; do
            if dotfiles_integrity_match "$path" "$expected" "$source"; then return 0; fi
        done
    done
    die "No se puede demostrar la huella historica para $dst; se conserva el indice."
}

dotfiles_integrity_stage() {
    local path="$1" content="$2" expected="$3" digest
    digest="$(sha256sum -- "$path")" || die "Metadato ilegible: $path"
    [[ "${digest%% *}" == "$expected" ]] || die "Metadato cambio durante validacion: $path"
    INTEGRITY_FILES+=("$path")
    INTEGRITY_OLD+=("${digest%% *}")
    INTEGRITY_NEW+=("$content")
}

dotfiles_integrity_records() {
    local ids id dst backup object before after status source new_before new_after content hash meta expected i before_type
    ids="$(dotfiles_backup_ids)" || die "Indice ilegible."
    # No convertir una transaccion C3 incompleta: requiere analizar su fase
    # exacta antes de tocar metadatos. No se cierra por heuristica.
    dotfiles_backups_require_ready
    dotfiles_links_validate_paths 0
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        dotfiles_backup_load "$id"
        case "${DOTFILES_BACKUP[kind]}" in
            git)
                local values="$DOTFILES_BACKUP_DIR/values"
                [[ -f "$values" && ! -L "$values" && -O "$values" && "$(stat -c %a -- "$values")" == 600 ]] ||
                    die "Valores Git invalidos: $id"
                hash="$(sha256sum -- "$values")" || die "Valores Git ilegibles: $id"
                [[ "${hash%% *}" == "${DOTFILES_BACKUP[before]}" ]] || die "Valores Git alterados: $id"
                continue ;;
            revision) continue ;;
        esac
        dst="${DOTFILES_BACKUP[destination]}"
        backup="${DOTFILES_BACKUP[backup]}"
        object="${DOTFILES_BACKUP[object]}"
        dotfiles_link_record_destination "$id" "$dst" "$object"
        dotfiles_link_backup_path "$dst" "$backup"
        dotfiles_path_owner "$dst"
        INTEGRITY_BACKUP[$id]="$backup"
        INTEGRITY_GROUP[$dst]="${INTEGRITY_GROUP[$dst]:-} $id"
        if [[ "$DOTFILES_BACKUP_STATUS" == applied ]]; then INTEGRITY_LATEST[$dst]="$id"; fi
    done <<< "$ids"
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        meta="$DOTFILES_BACKUPS_DIR/$id/meta"
        [[ -f "$meta" && ! -L "$meta" && -O "$meta" ]] || die "Metadato incompatible: $id"
        expected="$(sha256sum -- "$meta")" || die "Metadato ilegible: $id"
        expected="${expected%% *}"
        dotfiles_backup_load "$id"
        [[ "${DOTFILES_BACKUP[kind]}" == link ]] || continue
        dst="${DOTFILES_BACKUP[destination]}"
        backup="${DOTFILES_BACKUP[backup]}"
        before="${DOTFILES_BACKUP[before]}"
        after="${DOTFILES_BACKUP[after]}"
        source="${DOTFILES_BACKUP[source]}"
        status="$DOTFILES_BACKUP_STATUS"
        before_type="${DOTFILES_BACKUP[type]}"
        if [[ "$status" == applied ]]; then
            dotfiles_integrity_expect "$backup" "$before"
            new_before="$INTEGRITY_MATCH"
            [[ "$(dotfiles_object_type "$INTEGRITY_MATCH_PATH")" == "$before_type" ]] ||
                die "Tipo de respaldo incompatible: $id"
            dotfiles_integrity_expect "${backup%/*}/next" absent
            dotfiles_integrity_expect "${backup%/*}/replaced" absent
            if [[ "${INTEGRITY_LATEST[$dst]}" == "$id" ]]; then
                dotfiles_integrity_expect "$dst" "$after" "$source"
                if [[ "${DOTFILES_BACKUP[object]}" != artifact-* ]]; then
                    dotfiles_links_validate_paths
                    for i in "${!DOTFILES_LINK_EFFECTIVE[@]}"; do
                        [[ "${DOTFILES_LINK_EFFECTIVE[i]}" == "$dst" ]] || continue
                        dotfiles_link_matches "${DOTFILES_LINK_SOURCES[i]}" "$dst" ||
                            die "Enlace activo distinto del manifiesto: $dst"
                    done
                fi
            else
                dotfiles_integrity_history "$dst" "$after" "$source"
            fi
            new_after="$INTEGRITY_MATCH"
        else
            # Restaurado: el enlace desplazado o el next nunca publicado
            # conserva exactamente after. El original puede estar en otra
            # operacion del mismo destino.
            dotfiles_integrity_expect "$backup" absent
            if dotfiles_integrity_match "${backup%/*}/replaced" "$after" "$source"; then
                new_after="$INTEGRITY_MATCH"
                dotfiles_integrity_expect "${backup%/*}/next" absent
            else
                dotfiles_integrity_expect "${backup%/*}/next" "$after" "$source"
                new_after="$INTEGRITY_MATCH"
                dotfiles_integrity_expect "${backup%/*}/replaced" absent
            fi
            if [[ "$before" == absent ]]; then
                [[ "$before_type" == absent ]] || die "Tipo anterior incompatible: $id"
                new_before=absent
            else
                dotfiles_integrity_history "$dst" "$before"
                new_before="$INTEGRITY_MATCH"
                [[ "$(dotfiles_object_type "$INTEGRITY_MATCH_PATH")" == "$before_type" ]] ||
                    die "Tipo de respaldo historico incompatible: $id"
            fi
        fi
        if [[ "$before" != "$new_before" || "$after" != "$new_after" ]]; then
            content="$(sed -e "s/^before=.*/before=$new_before/" -e "s/^after=.*/after=$new_after/" "$DOTFILES_BACKUP_DIR/meta")"
            dotfiles_integrity_stage "$DOTFILES_BACKUP_DIR/meta" "$content" "$expected"
            log "C3 $id: huellas anteriores demostradas; conversion v2."
        fi
    done <<< "$ids"
    dotfiles_git_config_preflight
}

dotfiles_integrity_artifacts() {
    local module i container name active target suffix dst id version cpu sha url fingerprint expected candidate_arch
    local -A seen=()
    for module in "${DOTFILES_ARTIFACT_MODULES[@]}"; do
        [[ ! ${seen[$module]+yes} ]] || continue
        seen[$module]=1
        dotfiles_artifact_links_paths "$module"
        dotfiles_artifact_root "$module"
        [[ -d "$ART_ROOT" ]] || continue
        active="$ART_ACTIVE"
        target=""
        if [[ -e "$active" || -L "$active" ]]; then
            [[ -L "$active" && ${INTEGRITY_LATEST[$active]+yes} ]] || die "Active ajeno: $active"
            target="$(readlink -- "$active")" || die "Active ilegible: $active"
            for i in "${!DOTFILES_ARTIFACT_EFFECTIVE[@]}"; do
                dst="${DOTFILES_ARTIFACT_EFFECTIVE[i]}"
                suffix="${DOTFILES_ARTIFACT_SUFFIXES[i]}"
                [[ ${INTEGRITY_LATEST[$dst]+yes} && -L "$dst" ]] || die "Activador C4 ausente o ajeno: $dst"
                id="${INTEGRITY_LATEST[$dst]}"
                dotfiles_backup_load "$id"
                [[ "${DOTFILES_BACKUP[object]}" == "${DOTFILES_ARTIFACT_NAMES[i]}" ]] || die "Propiedad C4 incompatible: $dst"
                if [[ -z "$suffix" ]]; then name="$target"
                elif [[ "$suffix" == . ]]; then name="$active/payload"
                else name="$active/payload/$suffix"; fi
                [[ "$(readlink -- "$dst")" == "$name" && -e "$dst" ]] || die "Activador C4 incompatible: $dst"
            done
        fi
        local found=0
        for container in "$ART_ROOT"/*; do
            [[ -e "$container" || -L "$container" ]] || continue
            name="${container##*/}"
            [[ "$name" != active ]] || continue
            if [[ ! "$name" =~ ^[0-9]+(\.[0-9]+)+(-b)?-(x86_64|aarch64|any)-[a-f0-9]{64}$ ]]; then
                # No adoptar directorios ajenos ni respaldos de activadores.
                [[ ! -e "$container/receipt" && ! -L "$container/receipt" ]] || die "Recibo fuera del contrato: $container"
                continue
            fi
            dotfiles_artifact_receipt "$container" 0
            expected="$RECEIPT_META_SHA"
            version="$RECEIPT_VERSION"; cpu="$RECEIPT_ARCH"; sha="$RECEIPT_SHA"; url="$RECEIPT_URL"; fingerprint="$RECEIPT_FINGERPRINT"
            dotfiles_artifact_contract "$module" || die "Artefacto desconocido."
            if [[ "$version" == "$ART_VERSION" ]]; then
                candidate_arch="$cpu"; [[ "$cpu" != any ]] || candidate_arch="$(uname -m)"
                dotfiles_artifact_catalog "$module" "$candidate_arch" || die "Catalogo incompatible: $module"
                [[ "$cpu" == "$ART_ARCH" && "$sha" == "$ART_SHA" && "$url" == "$ART_URL" ]] ||
                    die "Recibo distinto del catalogo: $container"
            fi
            if [[ "$target" == "$container" ]]; then
                found=1
                # Misma comprobacion de arquitectura que el consumidor.
                local arch
                arch="$(uname -m)"; [[ "$arch" != arm64 ]] || arch=aarch64
                [[ "$cpu" == "$arch" || ( "$cpu" == any && ( "$module" == fonts || "$module" == pdk-gf180 || "$module" == pdk-sky130 || "$module" == orfs ) ) ]] ||
                    die "Active de arquitectura incompatible: $container"
            fi
            dotfiles_integrity_expect "$container/payload" "$fingerprint"
            if [[ "$fingerprint" != "$INTEGRITY_MATCH" ]]; then
                dotfiles_integrity_stage "$container/receipt" "$version|$cpu|$sha|$url|$INTEGRITY_MATCH" "$expected"
                log "C4 $module $version: huella anterior demostrada; conversion v2."
            fi
        done
        [[ -z "$target" || "$found" == 1 ]] || die "Active sin recibo comprobado: $active"
    done
}

dotfiles_integrity_metadata_unchanged() {
    local path="$1" expected="$2" digest
    [[ -f "$path" && ! -L "$path" && -O "$path" && "$(stat -c %a -- "$path")" == 600 &&
       "$(realpath -m -- "$(dirname -- "$path")")" == "$(realpath -ms -- "$(dirname -- "$path")")" ]] || return 1
    digest="$(sha256sum -- "$path")" || return 1
    [[ "${digest%% *}" == "$expected" ]]
}

dotfiles_integrity_publish() {
    local i path temporary journal
    (( ${#INTEGRITY_FILES[@]} )) || return 0
    # Prevalidar todos los bytes antes de publicar cualquiera. Conservar los
    # originales exactos en un directorio privado fuera del indice numerado.
    for i in "${!INTEGRITY_FILES[@]}"; do
        dotfiles_integrity_metadata_unchanged "${INTEGRITY_FILES[i]}" "${INTEGRITY_OLD[i]}" ||
            die "Metadato cambio durante migracion: ${INTEGRITY_FILES[i]}"
    done
    journal="$(umask 077; mktemp -d "$DOTFILES_STATE_DIR/integrity-v2.XXXXXX")" || die "No se pudo respaldar la migracion."
    for i in "${!INTEGRITY_FILES[@]}"; do
        path="${INTEGRITY_FILES[i]}"
        (umask 077; cp -- "$path" "$journal/$i.original" &&
            printf '%s\n' "$path" > "$journal/$i.path" &&
            printf '%s\n' "${INTEGRITY_NEW[i]}" > "$journal/$i.new" &&
            printf '%s\n' "${INTEGRITY_OLD[i]}" > "$journal/$i.sha256") || die "No se pudo guardar evidencia: $journal"
        dotfiles_integrity_metadata_unchanged "$journal/$i.original" "${INTEGRITY_OLD[i]}" || die "Copia de migracion incompatible."
    done
    sync -f "$journal" || die "No se pudo persistir la evidencia de migracion: $journal"
    log "Evidencia original y propuesta v2: $journal"
    for i in "${!INTEGRITY_FILES[@]}"; do
        path="${INTEGRITY_FILES[i]}"
        dotfiles_integrity_metadata_unchanged "$path" "${INTEGRITY_OLD[i]}" || die "Metadato cambio: $path"
        temporary="$(umask 077; mktemp -- "$(dirname -- "$path")/.integrity.XXXXXX")" || die "No se pudo preparar $path"
        printf '%s\n' "${INTEGRITY_NEW[i]}" > "$temporary" &&
            mv -fT -- "$temporary" "$path" || die "Migracion interrumpida; evidencia en $journal"
    done
}

# A5.6 no es un instalador. Solo reconocer su revision sobre el Core ya
# aplicado tras doctor completo, sin cambiar selecciones ni ejecutar APT.
dotfiles_integrity_revision_check() {
    local head="$1" base=5e2a337938e78dce1ab8be2c35f47fa346f3925a path
    [[ -z "$DOTFILES_PENDING_COMMIT" &&
       ( "$DOTFILES_APPLIED_COMMIT" == "$base" || "$DOTFILES_APPLIED_COMMIT" == a58e34f2f01739a23684362f481bf0e27d38689a || "$DOTFILES_APPLIED_COMMIT" == "$head" ) ]] ||
        die "Estado aplicado no corresponde a Core Installation Release o hay una operacion pendiente."
    [[ "$(dotfiles_git_read symbolic-ref --quiet --short HEAD)" == dev ]] || die "A5.6 se reconoce solo en dev."
    dotfiles_state_guard "$head"
    dotfiles_git_read merge-base --is-ancestor "$base" "$head" || die "Revision ajena a A5.6."
    local changes
    changes="$(dotfiles_git_read diff --name-only "$base" "$head")" || die "No se pudo comprobar la revision."
    while IFS= read -r path; do
        case "$path" in
            ""|bin/dotfiles|bin/check.sh|lib/backups.sh|lib/links.sh|lib/artifacts.sh|lib/integrity.sh|tests/integrity.py|tests/recovery.py|tests/artifacts.py|tests/cli.sh|setup/INTEGRITY_A56.md|setup/RECOVERY.md|setup/ARTIFACTS.md|README.md) ;;
            *) die "Revision contiene cambios fuera de A5.6: $path" ;;
        esac
    done <<< "$changes"
    dotfiles_git_clean
}

dotfiles_integrity_migrate() {
    local dry="$1" mark="$2" head=""
    INTEGRITY_DEVICE="$3"
    declare -gA INTEGRITY_FPS=() INTEGRITY_BACKUP=() INTEGRITY_GROUP=() INTEGRITY_LATEST=()
    declare -ga INTEGRITY_FILES=() INTEGRITY_OLD=() INTEGRITY_NEW=()
    dotfiles_state_load
    [[ -d "$DOTFILES_STATE_DIR" ]] || die "No hay estado existente para migrar."
    if [[ "$dry" == 0 ]]; then dotfiles_state_lock; fi
    if [[ "$mark" == 1 ]]; then
        dotfiles_path_owner "$DOTFILES_STATE_FILE"
        [[ -f "$DOTFILES_STATE_FILE" && ! -L "$DOTFILES_STATE_FILE" ]] || die "Sin estado aplicado para reconocer."
        head="$(dotfiles_git_head)"
        dotfiles_integrity_revision_check "$head"
    fi
    dotfiles_integrity_records
    dotfiles_integrity_artifacts
    log "Metadatos a convertir: ${#INTEGRITY_FILES[@]}"
    if [[ "$dry" == 1 ]]; then log "Solo lectura: no se modifico el estado."; return 0; fi
    dotfiles_integrity_publish
    if [[ "$mark" == 1 && "$DOTFILES_APPLIED_COMMIT" != "$head" ]]; then
        local state_digest state_after
        state_digest="$(sha256sum -- "$DOTFILES_STATE_FILE")" || die "Estado ilegible."
        DOTFILES_DOCTOR_ALLOW_PENDING=1 bash "$DOTFILES_ROOT/bin/doctor.sh" ||
            die "Huellas convertidas, doctor no satisfactorio: no se marca revision aplicada."
        [[ "$(dotfiles_git_head)" == "$head" ]] || die "Revision cambio durante doctor."
        state_after="$(sha256sum -- "$DOTFILES_STATE_FILE")" || die "Estado ilegible."
        [[ "$state_digest" == "$state_after" ]] || die "Estado cambio durante doctor."
        dotfiles_integrity_revision_check "$head"
        local original
        original="$(umask 077; mktemp "$DOTFILES_STATE_DIR/install.state.integrity.XXXXXX")"
        cp -- "$DOTFILES_STATE_FILE" "$original" || die "No se pudo preservar install.state."
        cmp -s -- "$original" "$DOTFILES_STATE_FILE" || die "Estado anterior no coincide con su copia."
        DOTFILES_APPLIED_COMMIT="$head"
        dotfiles_state_write
        log "Revision aplicada reconocida tras doctor; estado anterior: $original"
    fi
}
