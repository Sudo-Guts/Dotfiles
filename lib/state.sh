#!/usr/bin/env bash
# Estado de instalación: datos validados, nunca código ejecutado con source.

dotfiles_state_paths() {
    local state_root="${XDG_STATE_HOME:-$HOME/.local/state}" lexical root
    [[ "$state_root" == /* ]] || die "XDG_STATE_HOME debe ser una ruta absoluta."
    [[ ! "$state_root" =~ [[:cntrl:]] ]] || die "XDG_STATE_HOME invalido."
    lexical="$(realpath -ms -- "$state_root/dotfiles")" || die "Ruta de estado invalida."
    DOTFILES_STATE_DIR="$(realpath -m -- "$state_root/dotfiles")" || die "Ruta de estado invalida."
    [[ "$lexical" == "$DOTFILES_STATE_DIR" && "$DOTFILES_STATE_DIR" != / ]] ||
        die "Ruta de estado con padres simbolicos o protegidos."
    for root in "$DOTFILES_ROOT" "${DOTFILES_VALIDATE_LIVE_ROOT:-$DOTFILES_ROOT}"; do
        [[ "$DOTFILES_STATE_DIR" != "$root" && "$DOTFILES_STATE_DIR" != "$root/"* &&
           "$root" != "$DOTFILES_STATE_DIR/"* ]] || die "El estado debe quedar fuera del repositorio."
    done
    [[ ! -e "$DOTFILES_STATE_DIR" || ( -d "$DOTFILES_STATE_DIR" && -O "$DOTFILES_STATE_DIR" ) ]] ||
        die "Directorio de estado invalido o de otro propietario."
    DOTFILES_STATE_FILE="$DOTFILES_STATE_DIR/install.state"
    [[ ! -L "$DOTFILES_STATE_FILE" && ( ! -e "$DOTFILES_STATE_FILE" || -f "$DOTFILES_STATE_FILE" ) ]] || die "Archivo de estado inválido."
}

dotfiles_state_load() {
    local key value schema=""
    local -A seen=()
    dotfiles_state_paths
    DOTFILES_APPLIED_COMMIT=""
    DOTFILES_PENDING_COMMIT=""
    DOTFILES_WITH_RISCV=0
    # Los campos retirados del esquema 1–4 solo se leen y reescriben
    # para conservar el historial y la compatibilidad con otras revisiones.
    DOTFILES_WITH_DOCKER=0
    # Campo gnome de los esquemas 1-4: dato historico, nunca una seleccion
    # de Desktop. Conservar su valor al instalar, actualizar o migrar.
    DOTFILES_WITH_GNOME=0
    DOTFILES_WITH_APACHE=0
    DOTFILES_WITH_SSH=0
    DOTFILES_WITH_AVR=0
    DOTFILES_WITH_STM32=0
    [[ -f "$DOTFILES_STATE_FILE" ]] || return 0
    [[ -r "$DOTFILES_STATE_FILE" ]] || die "No se puede leer el estado; revisa sus permisos."
    if IFS= read -r -d '' value < "$DOTFILES_STATE_FILE"; then
        die "El estado contiene un byte NUL; no se modifico."
    fi
    while IFS='=' read -r key value || [[ -n "$key" ]]; do
        [[ -n "$key" && ! ${seen[$key]+yes} ]] || die "Estado incompleto o duplicado: $key"
        seen[$key]=1
        case "$key" in
            schema)
                [[ "$value" == 1 || "$value" == 2 || "$value" == 3 || "$value" == 4 ]] || die "Versión de estado no soportada: $value. Se admiten las versiones 1 a 4."
                schema="$value" ;;
            applied_commit|pending_commit)
                [[ -z "$value" || "$value" =~ ^[[:xdigit:]]{40}$ || "$value" =~ ^[[:xdigit:]]{64}$ ]] || die "Commit inválido en el estado."
                if [[ "$key" == applied_commit ]]; then DOTFILES_APPLIED_COMMIT="$value"; else DOTFILES_PENDING_COMMIT="$value"; fi ;;
            riscv|docker|gnome|apache|ssh|avr|stm32)
                [[ "$value" == 0 || "$value" == 1 ]] || die "Componente inválido en el estado: $key"
                case "$key" in
                    riscv) DOTFILES_WITH_RISCV="$value" ;;
                    docker) DOTFILES_WITH_DOCKER="$value" ;;
                    gnome) DOTFILES_WITH_GNOME="$value" ;;
                    apache) DOTFILES_WITH_APACHE="$value" ;;
                    ssh) DOTFILES_WITH_SSH="$value" ;;
                    avr) DOTFILES_WITH_AVR="$value" ;;
                    stm32) DOTFILES_WITH_STM32="$value" ;;
                esac ;;
            *) die "Campo de estado desconocido: $key" ;;
        esac
    done < "$DOTFILES_STATE_FILE"
    for key in schema applied_commit pending_commit riscv docker gnome; do
        [[ ${seen[$key]+yes} ]] || die "El estado está incompleto; no se modificó."
    done
    if [[ "$schema" == 1 ]]; then
        (( ${#seen[@]} == 6 )) || die "Campos incompatibles con la versión de estado."
    elif [[ "$schema" == 2 ]]; then
        [[ ${seen[apache]+yes} && ${seen[ssh]+yes} ]] || die "El estado está incompleto; no se modificó."
        (( ${#seen[@]} == 8 )) || die "Campos incompatibles con la versión de estado."
    else
        [[ ${seen[apache]+yes} && ${seen[ssh]+yes} && ${seen[avr]+yes} ]] || die "El estado está incompleto; no se modificó."
        if [[ "$schema" == 3 ]]; then
            (( ${#seen[@]} == 9 )) || die "Campos incompatibles con la versión de estado."
        else
            [[ ${seen[stm32]+yes} ]] || die "El estado está incompleto; no se modificó."
        fi
    fi
}

# Solo informar el valor leido: incluso 1 puede proceder de una sesion
# detectada por una version antigua. No comprobar disponibilidad grafica.
dotfiles_state_gnome_summary() {
    if [[ -f "$DOTFILES_STATE_FILE" ]]; then
        printf 'Estado historico GNOME: gnome=%s (no autoriza cambios graficos).\n' "$DOTFILES_WITH_GNOME"
    else
        printf 'Estado historico GNOME: sin estado previo (gnome=0 por defecto; no autoriza cambios graficos).\n'
    fi
}

dotfiles_state_lock() {
    local mode="${1:-load}" old_umask
    require_command flock
    dotfiles_state_paths
    (umask 077; mkdir -p -- "$DOTFILES_STATE_DIR")
    [[ ! -L "$DOTFILES_STATE_DIR/install.lock" &&
       ( ! -e "$DOTFILES_STATE_DIR/install.lock" || ( -f "$DOTFILES_STATE_DIR/install.lock" && -O "$DOTFILES_STATE_DIR/install.lock" ) ) ]] || die "Archivo de bloqueo inválido."
    # El descriptor se conserva al reiniciar update y en sus modulos hijos.
    if [[ "$(readlink -- "/proc/$$/fd/9" 2>/dev/null || true)" == "$DOTFILES_STATE_DIR/install.lock" ]]; then
        flock -n 9 || die "Otra instalación está en curso."
    else
        old_umask="$(umask)"
        umask 077
        exec 9>>"$DOTFILES_STATE_DIR/install.lock"
        umask "$old_umask"
        flock -n 9 || die "Otra instalación o actualización está en curso."
    fi
    if [[ "$mode" == load ]]; then dotfiles_state_load; fi
}

dotfiles_state_write() {
    local temporary
    temporary="$(umask 077; mktemp -- "$DOTFILES_STATE_DIR/.install.state.XXXXXX")"
    # Compartir el formato con la rama STM32 conserva también su selección.
    # gnome se vuelve a escribir sin inferirlo de la sesion actual.
    if ! printf 'schema=4\napplied_commit=%s\npending_commit=%s\nriscv=%s\ndocker=%s\ngnome=%s\napache=%s\nssh=%s\navr=%s\nstm32=%s\n' \
        "$DOTFILES_APPLIED_COMMIT" "$DOTFILES_PENDING_COMMIT" "$DOTFILES_WITH_RISCV" \
        "$DOTFILES_WITH_DOCKER" "$DOTFILES_WITH_GNOME" "$DOTFILES_WITH_APACHE" "$DOTFILES_WITH_SSH" "$DOTFILES_WITH_AVR" "$DOTFILES_WITH_STM32" > "$temporary"; then
        rm -f -- "$temporary"
        die "No se pudo guardar el estado."
    fi
    mv -fT -- "$temporary" "$DOTFILES_STATE_FILE" || { rm -f -- "$temporary"; die "No se pudo guardar el estado."; }
}

# Git status puede refrescar el indice aun en una consulta. Desactivar
# bloqueos opcionales, fsmonitor y fetch implicito de clones parciales.
dotfiles_git_read() {
    GIT_OPTIONAL_LOCKS=0 GIT_NO_LAZY_FETCH=1 command git -c core.fsmonitor=false \
        -C "${DOTFILES_VALIDATE_LIVE_ROOT:-$DOTFILES_ROOT}" "$@"
}

# Git 2.43 (Noble) no reconoce GIT_NO_LAZY_FETCH. En un clon parcial,
# incluso una consulta de objetos puede traer datos. Consultar solo config
# primero y rechazar esa modalidad en vez de provocar fetch implicito.
dotfiles_git_require_local_objects() {
    local configuration key value code
    if configuration="$(dotfiles_git_read config --get-regexp '^(extensions\.partialclone|remote\..*\.promisor)$' 2>/dev/null)"; then
        while read -r key value; do
            case "$key" in
                extensions.partialclone)
                    die "Clon parcial detectado; plan/preflight requieren un clon completo para no hacer fetch implicito." ;;
                remote.*.promisor)
                    case "${value,,}" in
                        false|no|off|0) ;;
                        *) die "Clon parcial detectado (remote promisor); plan/preflight requieren un clon completo para no hacer fetch implicito." ;;
                    esac ;;
            esac
        done <<< "$configuration"
    else
        code=$?
        (( code == 1 )) || die "No se pudo comprobar la configuracion local de Git."
    fi
}

dotfiles_git_head() {
    local root
    root="$(dotfiles_git_read rev-parse --show-toplevel 2>/dev/null)" || die "Este comando requiere un clon Git."
    [[ "$(realpath -e -- "$root")" == "$DOTFILES_ROOT" ]] || die "La raíz no corresponde al repositorio Git."
    dotfiles_git_read rev-parse --verify HEAD
}

dotfiles_git_clean() {
    local status
    status="$(dotfiles_git_read status --porcelain --untracked-files=normal)" || die "No se pudo comprobar el estado Git."
    [[ -z "$status" ]] || die "Hay cambios locales en los dotfiles; guárdalos antes de instalar o actualizar."
}

dotfiles_state_guard() {
    local target="$1" previous
    for previous in "$DOTFILES_APPLIED_COMMIT" "$DOTFILES_PENDING_COMMIT"; do
        [[ -n "$previous" ]] || continue
        dotfiles_git_read cat-file -e "$previous^{commit}" 2>/dev/null ||
            die "No se puede verificar el commit aplicado o pendiente $previous; falta historial Git. Si es un clon superficial, recupera su historial. Si cambiaste a un repositorio con otro historial, usa: bash bin/dotfiles install --migrate-state."
        dotfiles_git_read merge-base --is-ancestor "$previous" "$target" ||
            die "Esta revisión no contiene el último commit aplicado o pendiente. Usa una rama que lo incluya o, si quieres aplicar esta rama, ejecuta: bash bin/dotfiles install --migrate-state."
    done
}

# La migración se solicita únicamente con install --migrate-state. El estado
# anterior se respalda antes de comenzar; install registrará el nuevo intento
# pendiente y solo lo marcará como aplicado cuando termine correctamente.
dotfiles_state_migrate() {
    local target="$1" previous backup needs_migration=0
    for previous in "$DOTFILES_APPLIED_COMMIT" "$DOTFILES_PENDING_COMMIT"; do
        [[ -n "$previous" ]] || continue
        if ! git -C "$DOTFILES_ROOT" cat-file -e "$previous^{commit}" 2>/dev/null ||
           ! git -C "$DOTFILES_ROOT" merge-base --is-ancestor "$previous" "$target"; then
            needs_migration=1
        fi
    done
    if (( needs_migration == 0 )); then
        log "El estado ya es compatible con esta revisión; no necesita migración."
        return 0
    fi

    backup="$(umask 077; mktemp -- "$DOTFILES_STATE_DIR/install.state.backup.XXXXXX")" ||
        die "No se pudo crear el respaldo del estado; no se migró."
    if ! cp -- "$DOTFILES_STATE_FILE" "$backup"; then
        rm -f -- "$backup"
        die "No se pudo respaldar el estado; no se migró."
    fi
    log "Estado anterior respaldado en $backup"
    DOTFILES_APPLIED_COMMIT=""
    DOTFILES_PENDING_COMMIT=""
    log "Migrando a esta revisión; se conservan los componentes opcionales elegidos."
}
