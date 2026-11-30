#!/usr/bin/env bash
# Preflight y plan de solo lectura. Requiere common, modules, state y links.
# No ejecuta instaladores ni herramientas encontradas en PATH.
source "$DOTFILES_ROOT/lib/git-config.sh"
source "$DOTFILES_ROOT/lib/artifacts.sh"
source "$DOTFILES_ROOT/lib/zsh-revisions.sh"

dotfiles_plan_note() {
    local level="$1"
    shift
    case "$level" in
        BLOQUEO) DOTFILES_PLAN_BLOCKS=$((DOTFILES_PLAN_BLOCKS + 1)) ;;
        AVISO) DOTFILES_PLAN_WARNINGS=$((DOTFILES_PLAN_WARNINGS + 1)) ;;
        OK) DOTFILES_PLAN_OK=$((DOTFILES_PLAN_OK + 1)) ;;
    esac
    if [[ "$DOTFILES_PLAN_DETAIL" == 1 || "$level" == BLOQUEO || "$level" == AVISO ]]; then
        log "[$level] $*"
    fi
}

dotfiles_plan_reset() {
    DOTFILES_PLAN_DETAIL="$1"
    DOTFILES_PLAN_BLOCKS=0
    DOTFILES_PLAN_WARNINGS=0
    DOTFILES_PLAN_OK=0
}

# Usar las validaciones existentes incluso cuando die termina el subshell.
dotfiles_plan_validate() {
    local message
    if message="$("$@" 2>&1)"; then
        return 0
    else
        dotfiles_plan_note BLOQUEO "${message:-Validacion fallida: $1}"
        return 1
    fi
}

dotfiles_paths_preflight() {
    local directory resolved lock
    [[ "$HOME" == /* && -d "$HOME" && -x "$HOME" ]] ||
        die "HOME no es un directorio absoluto accesible."
    for directory in "$HOME" "${XDG_CONFIG_HOME:-$HOME/.config}" \
        "${XDG_DATA_HOME:-$HOME/.local/share}" "${XDG_STATE_HOME:-$HOME/.local/state}" \
        "${XDG_CACHE_HOME:-$HOME/.cache}"; do
        [[ "$directory" == /* ]] || die "Ruta HOME/XDG no absoluta: $directory"
        resolved="$(realpath -m -- "$directory")" || die "Ruta HOME/XDG invalida: $directory"
        [[ "$resolved" != / && "$resolved" != "$DOTFILES_ROOT" && "$resolved" != "$DOTFILES_ROOT/"* ]] ||
            die "Ruta HOME/XDG protegida: $directory"
        dotfiles_path_writable_dir "$directory"
    done
    dotfiles_links_preflight
    dotfiles_path_writable_dir "$DOTFILES_STATE_DIR"
    dotfiles_path_owner "$DOTFILES_STATE_DIR"
    dotfiles_path_owner "$DOTFILES_STATE_FILE"
    lock="$DOTFILES_STATE_DIR/install.lock"
    [[ ! -L "$lock" && ( ! -e "$lock" || ( -f "$lock" && -w "$lock" ) ) ]] ||
        die "Archivo de bloqueo invalido o no escribible: $lock"
    dotfiles_path_owner "$lock"
}

# Informacion del proveedor actualmente declarado, no un instalador alternativo.
# ABI: evidencia estatica de Fase B, solo del artefacto publicado x86_64
# en esas versiones. Otros pines/arquitecturas no heredan esa evidencia.
dotfiles_provider_info() {
    local module="$1" arch="$DOTFILES_PLATFORM_ARCH" nvim_arch ts_arch
    DOTFILES_PROVIDER_COMMAND=""
    DOTFILES_PROVIDER_PACKAGE=""
    DOTFILES_PROVIDER_MIN=""
    DOTFILES_PROVIDER_TARGET=""
    DOTFILES_PROVIDER_ASSET=""
    DOTFILES_PROVIDER_GLIBC=""
    DOTFILES_PROVIDER_EXTRA_ABI=""
    DOTFILES_PROVIDER_HASH=""
    case "$arch" in
        x86_64) nvim_arch=x86_64; ts_arch=x64 ;;
        aarch64|arm64) arch=aarch64; nvim_arch=arm64; ts_arch=arm64 ;;
        *) nvim_arch=""; ts_arch="" ;;
    esac
    case "$module" in
        nvim)
            DOTFILES_PROVIDER_COMMAND=nvim
            DOTFILES_PROVIDER_PACKAGE=neovim
            DOTFILES_PROVIDER_MIN="$NVIM_MIN_VERSION"
            DOTFILES_PROVIDER_TARGET="$NVIM_VERSION"
            DOTFILES_PROVIDER_ASSET="https://github.com/neovim/neovim/releases/tag/$NVIM_VERSION; nvim-linux-$nvim_arch.tar.gz"
            if [[ "$arch" == x86_64 && "${NVIM_VERSION#v}" == 0.12.5 ]]; then DOTFILES_PROVIDER_GLIBC=2.34; fi ;;
        kitty)
            DOTFILES_PROVIDER_COMMAND=kitty
            DOTFILES_PROVIDER_PACKAGE=kitty
            DOTFILES_PROVIDER_MIN="$KITTY_MIN_VERSION"
            DOTFILES_PROVIDER_TARGET="$KITTY_VERSION"
            DOTFILES_PROVIDER_ASSET="https://github.com/kovidgoyal/kitty/releases/tag/v${KITTY_VERSION#v}"
            if [[ "$arch" == x86_64 && "${KITTY_VERSION#v}" == 0.49.1 ]]; then
                DOTFILES_PROVIDER_GLIBC=2.35
                DOTFILES_PROVIDER_EXTRA_ABI="GLIBCXX_3.4.29 observado; bibliotecas dinamicas pendientes de comprobar"
            fi ;;
        treesitter-cli)
            DOTFILES_PROVIDER_COMMAND=tree-sitter
            DOTFILES_PROVIDER_PACKAGE=tree-sitter-cli
            DOTFILES_PROVIDER_MIN="$TREE_SITTER_MIN_VERSION"
            DOTFILES_PROVIDER_TARGET="$TREE_SITTER_VERSION"
            DOTFILES_PROVIDER_ASSET="https://github.com/tree-sitter/tree-sitter/releases/tag/$TREE_SITTER_VERSION; tree-sitter-cli-linux-$ts_arch.zip"
            if [[ "$arch" == x86_64 && "${TREE_SITTER_VERSION#v}" == 0.27.0 ]]; then DOTFILES_PROVIDER_GLIBC=2.39; fi ;;
        serie)
            DOTFILES_PROVIDER_COMMAND=serie
            DOTFILES_PROVIDER_TARGET="$SERIE_VERSION"
            DOTFILES_PROVIDER_MIN="$SERIE_MIN_VERSION"
            DOTFILES_PROVIDER_ASSET="https://github.com/lusingander/serie/releases/tag/$SERIE_VERSION; serie-${SERIE_VERSION#v}-$arch-unknown-linux-musl.tar.gz (SHA-256 fijado)" ;;
        vscode|zen|fastfetch)
            dotfiles_artifact_contract "$module" || return 1
            DOTFILES_PROVIDER_COMMAND="$ART_CMD"
            DOTFILES_PROVIDER_MIN="$ART_MIN"
            DOTFILES_PROVIDER_TARGET="$ART_VERSION"
            DOTFILES_PROVIDER_ASSET="artefacto oficial fijado en setup/artifacts.conf" ;;
        python)
            DOTFILES_PROVIDER_COMMAND=node
            DOTFILES_PROVIDER_PACKAGE=nodejs
            DOTFILES_PROVIDER_MIN=14.0.0 ;;
        *) return 1 ;;
    esac
    if [[ -z "$nvim_arch" && -n "$DOTFILES_PROVIDER_TARGET" ]]; then
        DOTFILES_PROVIDER_ASSET="sin artefacto declarado para $DOTFILES_PLATFORM_ARCH"
    elif [[ -n "$DOTFILES_PROVIDER_TARGET" ]] && dotfiles_artifact_catalog "$module" "$DOTFILES_PLATFORM_ARCH"; then
        DOTFILES_PROVIDER_ASSET="$ART_URL; $ART_SIZE bytes"
        DOTFILES_PROVIDER_HASH="$ART_SHA"
        DOTFILES_PROVIDER_GLIBC="${ART_GLIBC#-}"
    fi
}

# Comprobar las restricciones conocidas tanto en plan como antes de aplicar.
# El binario existente puede evitar la descarga. No confundir version de
# paquete, version no comprobable y ausencia de ejecutable.
dotfiles_providers_preflight() {
    local module binary current glibc candidate candidate_version message
    glibc="$(dotfiles_platform_glibc || true)"
    dotfiles_plan_note INFO "glibc detectada: ${glibc:-desconocida} (getconf)"
    for module in "${DOTFILES_SELECTED_MODULES[@]}"; do
        if dotfiles_artifact_contract "$module"; then
            if message="$(dotfiles_artifact_status "$module" 0 2>&1)"; then
                if [[ "$DOTFILES_PLAN_DETAIL" == 1 ]]; then printf '%s\n' "$message"; fi
            else
                dotfiles_plan_note BLOQUEO "$module: $message"
            fi
        fi
        if dotfiles_artifact_contract "$module" && [[ "$ART_MANAGED_ONLY" == 1 ]]; then
            if dotfiles_artifact_catalog "$module" "$DOTFILES_PLATFORM_ARCH"; then
                dotfiles_plan_note INFO "$module: $ART_URL; SHA-256 $ART_SHA; $ART_SIZE bytes; proveedor aislado."
                if [[ "$ART_GLIBC" != - && -n "$glibc" ]] && ! version_ge "$glibc" "$ART_GLIBC"; then
                    dotfiles_plan_note BLOQUEO "$module: glibc $glibc no satisface $ART_GLIBC."
                fi
                if [[ "$module" == klayout-python ]]; then
                    dotfiles_plan_note INFO "KLayout Python requiere CPython 3.12 x86_64; se confirma ABI antes de descargar."
                    if [[ "$DOTFILES_PLATFORM_ID" != ubuntu || "$DOTFILES_PLATFORM_VERSION" != 24.04 ]]; then
                        dotfiles_plan_note AVISO "KLayout Python: CPython 3.12 debe estar disponible; otras ABI no aprobadas."
                    fi
                fi
                dotfiles_plan_validate dotfiles_artifact_paths_preflight "$module" 1 || true
            else
                dotfiles_plan_note BLOQUEO "$module: sin artefacto para arquitectura $DOTFILES_PLATFORM_ARCH; no se usa un proveedor global."
            fi
            continue
        fi
        if [[ "$module" == fonts ]]; then
            if dotfiles_artifact_catalog fonts "$DOTFILES_PLATFORM_ARCH"; then
                dotfiles_plan_note INFO "fonts: $ART_URL; SHA-256 $ART_SHA; $ART_SIZE bytes."
            else
                dotfiles_plan_note BLOQUEO "fonts: sin artefacto con integridad fijada para el objetivo."
            fi
            continue
        fi
        dotfiles_provider_info "$module" || continue
        binary="$(type -P "$DOTFILES_PROVIDER_COMMAND" || true)"
        dotfiles_packages_binary_version "$binary" "$DOTFILES_PROVIDER_PACKAGE"
        current="$DOTFILES_BINARY_VERSION"
        dotfiles_plan_note INFO "$module: $DOTFILES_PROVIDER_COMMAND=${binary:-ausente}; minimo $DOTFILES_PROVIDER_MIN; version de paquete asociada=${DOTFILES_BINARY_PACKAGE_VERSION:-desconocida}"
        if [[ -n "$DOTFILES_PROVIDER_PACKAGE" && "$DOTFILES_PLAN_DETAIL" == 1 ]]; then
            candidate="${DOTFILES_PACKAGE_CANDIDATES[$DOTFILES_PROVIDER_PACKAGE]:-}"
            candidate_version="$(dotfiles_packages_upstream_version "$candidate" || true)"
            dotfiles_plan_note INFO "$module: candidato nativo $DOTFILES_PROVIDER_PACKAGE=${candidate:-desconocido (indices locales)}"
            if [[ -n "$candidate_version" ]] && ! version_ge "$candidate_version" "$DOTFILES_PROVIDER_MIN"; then
                dotfiles_plan_note AVISO "$module: proveedor nativo incompatible ($candidate, minimo $DOTFILES_PROVIDER_MIN); no satisface el requisito."
            fi
        fi
        if [[ -z "$DOTFILES_PROVIDER_TARGET" ]]; then
            if [[ -n "$current" ]] && ! version_ge "$current" "$DOTFILES_PROVIDER_MIN"; then
                if [[ "$DOTFILES_UPDATE" == 1 ]]; then
                    dotfiles_plan_note AVISO "Node $current no cumple el minimo; confirma un candidato compatible para update."
                else
                    dotfiles_plan_note BLOQUEO "Node $current no cumple el minimo $DOTFILES_PROVIDER_MIN; install conserva paquetes instalados. Resuelve el proveedor con Workstation."
                fi
            elif [[ -n "$binary" && -z "$current" ]]; then
                dotfiles_plan_note AVISO "Node existente: version no comprobable sin ejecutar; valida Node >= $DOTFILES_PROVIDER_MIN."
            fi
            continue
        fi
        dotfiles_plan_note INFO "$module: proveedor upstream previsto: $DOTFILES_PROVIDER_ASSET; objetivo $DOTFILES_PROVIDER_TARGET"
        if [[ -n "$DOTFILES_PROVIDER_HASH" ]]; then
            dotfiles_plan_note INFO "$module: SHA-256 fijado $DOTFILES_PROVIDER_HASH"
        elif [[ -z "$binary" ]] || { [[ -n "$current" ]] && ! binary_satisfies "$current" "$DOTFILES_PROVIDER_MIN" "$DOTFILES_PROVIDER_TARGET"; }; then
            dotfiles_plan_note BLOQUEO "$module: no hay artefacto con integridad fijada para el objetivo."
        else
            dotfiles_plan_note AVISO "$module: sin artefacto fijado; solo conservar un ejecutable compatible comprobado."
        fi
        if [[ -n "$current" ]] && binary_satisfies "$current" "$DOTFILES_PROVIDER_MIN" "$DOTFILES_PROVIDER_TARGET"; then
            dotfiles_plan_note OK "$module: version de paquete compatible; se preve conservar el ejecutable existente."
        elif [[ -z "$binary" || -n "$current" ]]; then
            dotfiles_plan_note PREVISTO "$module: requiere el proveedor upstream (ausente o version insuficiente)."
            dotfiles_plan_validate dotfiles_artifact_paths_preflight "$module" 1 || true
        else
            dotfiles_plan_note AVISO "$module: ejecutable existente con version desconocida; no se puede decidir si requiere descarga sin ejecutarlo."
        fi
        if ! version_ge "$DOTFILES_PROVIDER_TARGET" "$DOTFILES_PROVIDER_MIN"; then
            if [[ -z "$binary" ]] || { [[ -n "$current" ]] && ! binary_satisfies "$current" "$DOTFILES_PROVIDER_MIN" "$DOTFILES_PROVIDER_TARGET"; }; then
                dotfiles_plan_note BLOQUEO "$module: objetivo upstream $DOTFILES_PROVIDER_TARGET no cumple el minimo $DOTFILES_PROVIDER_MIN."
            else
                dotfiles_plan_note AVISO "$module: objetivo upstream $DOTFILES_PROVIDER_TARGET no cumple el minimo; comprueba si el ejecutable existente satisface el contrato."
            fi
        fi
        if [[ -n "$DOTFILES_PROVIDER_GLIBC" ]]; then
            dotfiles_plan_note INFO "$module: artefacto x86_64 con GLIBC_$DOTFILES_PROVIDER_GLIBC${DOTFILES_PROVIDER_EXTRA_ABI:+; $DOTFILES_PROVIDER_EXTRA_ABI}."
            if [[ -z "$glibc" ]]; then
                dotfiles_plan_note AVISO "$module: ABI del sistema desconocida; hay que verificarla antes de instalar el artefacto."
            elif ! version_ge "$glibc" "$DOTFILES_PROVIDER_GLIBC"; then
                if [[ -z "$binary" ]] || { [[ -n "$current" ]] && ! binary_satisfies "$current" "$DOTFILES_PROVIDER_MIN" "$DOTFILES_PROVIDER_TARGET"; }; then
                    dotfiles_plan_note BLOQUEO "$module: artefacto incompatible con glibc $glibc (requiere $DOTFILES_PROVIDER_GLIBC). Se necesita un proveedor compatible aprobado; no cambies glibc del sistema."
                else
                    dotfiles_plan_note AVISO "$module: artefacto incompatible con glibc $glibc (requiere $DOTFILES_PROVIDER_GLIBC); solo se evita si el ejecutable existente cumple el requisito. No descargar ese artefacto."
                fi
            fi
        else
            dotfiles_plan_note INFO "$module: sin restriccion glibc documentada para ese artefacto concreto; no equivale a ABI validada."
        fi
    done
}

# Preflight que se aplica de verdad antes de estado, enlaces o update.
# Los indices locales desconocidos no son un veto a APT: el backend puede
# refrescarlos al instalar. Los bloqueos comprobables si impiden aplicar.
dotfiles_apply_preflight() {
    dotfiles_vlsi_release_report
    dotfiles_paths_preflight
    dotfiles_git_config_preflight
    dotfiles_zsh_preflight
    dotfiles_plan_reset 0
    dotfiles_providers_preflight
    (( DOTFILES_PLAN_BLOCKS == 0 )) || die "Preflight: resuelve los bloqueos indicados antes de instalar."
}

dotfiles_plan_repository() {
    local branch upstream remote merge
    DOTFILES_PLAN_HEAD=""
    dotfiles_plan_note INFO "Repositorio: $DOTFILES_ROOT"
    if ! dotfiles_plan_validate dotfiles_git_require_local_objects; then
        return 0
    fi
    if DOTFILES_PLAN_HEAD="$(dotfiles_git_head 2>/dev/null)"; then
        dotfiles_plan_note INFO "Commit: $DOTFILES_PLAN_HEAD"
    else
        dotfiles_plan_note BLOQUEO "No se pudo identificar un clon Git con HEAD valido."
        return 0
    fi
    branch="$(dotfiles_git_read symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
    dotfiles_plan_note INFO "Rama: ${branch:-HEAD separado}"
    upstream="$(dotfiles_git_read rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
    if [[ -n "$upstream" ]]; then
        dotfiles_plan_note INFO "Upstream local: $upstream (sin fetch)"
    else
        remote=""
        merge=""
        if [[ -n "$branch" ]]; then
            remote="$(dotfiles_git_read config --get "branch.$branch.remote" || true)"
            merge="$(dotfiles_git_read config --get "branch.$branch.merge" || true)"
        fi
        dotfiles_plan_note AVISO "Upstream no resoluble localmente (remote=${remote:-ninguno}, ref=${merge:-ninguna}); update necesita upstream."
    fi
    if dotfiles_plan_validate dotfiles_git_clean; then
        dotfiles_plan_note OK "Arbol Git limpio"
    fi
}

dotfiles_plan_paths() {
    local i destination source message
    dotfiles_plan_note INFO "HOME=$HOME"
    dotfiles_plan_note INFO "XDG_CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}"
    dotfiles_plan_note INFO "XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}"
    dotfiles_plan_note INFO "XDG_STATE_HOME=${XDG_STATE_HOME:-$HOME/.local/state}"
    dotfiles_plan_note INFO "XDG_CACHE_HOME=${XDG_CACHE_HOME:-$HOME/.cache}"
    dotfiles_plan_note INFO "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-no definido}"
    if dotfiles_plan_validate dotfiles_paths_preflight; then
        dotfiles_plan_note OK "Destinos de enlaces y estado: validacion previa satisfecha"
    fi
    if message="$(
        dotfiles_links_validate_paths
        for i in "${!DOTFILES_LINK_EFFECTIVE[@]}"; do
            destination="${DOTFILES_LINK_EFFECTIVE[i]}"
            source="${DOTFILES_LINK_SOURCES[i]}"
            dotfiles_link_classify "$source" "$destination"
            log "Destino $destination: $DOTFILES_LINK_CLASS${DOTFILES_LINK_RECORD:+; respaldo $DOTFILES_LINK_RECORD}"
        done
        dotfiles_backups_report
        dotfiles_links_unindexed_report
    )"; then
        printf '%s\n' "$message"
    else
        dotfiles_plan_note BLOQUEO "No se pudo inspeccionar el indice o los destinos."
    fi
    if [[ -n "$DOTFILES_PLAN_HEAD" ]]; then
        if message="$(dotfiles_links_validate_paths && dotfiles_git_config_preflight 1)"; then
            printf '%s\n' "$message"
        else
            dotfiles_plan_note BLOQUEO "Configuracion global Git incompatible; revisa el error anterior."
        fi
    fi
    if message="$(dotfiles_zsh_preflight 2>&1)"; then
        printf '%s\n' "$message"
    else
        dotfiles_plan_note BLOQUEO "$message"
    fi
    # Inventario superficial de destinos auxiliares y de instalaciones antiguas.
    for destination in "$HOME/.local/kitty.app" "$HOME/.local/opt/nvim-$NVIM_VERSION" "$HOME/.local/bin/fd"; do
        if [[ -e "$destination" || -L "$destination" ]]; then
            dotfiles_plan_note INFO "Destino auxiliar preexistente: $destination (propiedad logica no demostrada)"
            if ! message="$(dotfiles_path_owner "$destination" 2>&1)"; then
                dotfiles_plan_note AVISO "$message (revision de propiedad del objeto auxiliar requerida)"
            fi
        else
            dotfiles_plan_note INFO "Destino auxiliar ausente: $destination"
        fi
    done
}

dotfiles_plan_packages() {
    local module name native path fallback command status version candidate font_marker
    local -a packages=()
    local -A seen=() resolved_packages=() resolved_commands=() resolved_states=() resolved_reasons=()
    for module in "${DOTFILES_SELECTED_MODULES[@]}"; do
        dotfiles_packages_resolve_module "$module"
        resolved_packages[$module]="${DOTFILES_RESOLVED_PACKAGES[*]}"
        resolved_commands[$module]="$DOTFILES_RESOLVED_COMMANDS"
        resolved_states[$module]="$DOTFILES_RESOLVED_STATE"
        resolved_reasons[$module]="$DOTFILES_RESOLVED_REASON"
        for name in "${DOTFILES_RESOLVED_PACKAGES[@]}"; do
            if [[ ! ${seen[$name]+yes} ]]; then
                seen[$name]=1
                packages+=("$name")
            fi
        done
        if dotfiles_provider_info "$module"; then
            native="$DOTFILES_PROVIDER_PACKAGE"
            if [[ -n "$native" && ! ${seen[$native]+yes} ]]; then
                seen[$native]=1
                packages+=("$native")
            fi
        fi
    done
    dotfiles_packages_candidates "${packages[@]}"
    seen=()
    for module in "${DOTFILES_SELECTED_MODULES[@]}"; do
        case "${resolved_states[$module]}" in
            native) status=nativo ;;
            none) status="sin paquetes nativos; mecanismo existente" ;;
            pending) status="pendiente; sin proveedor aprobado completo" ;;
        esac
        dotfiles_plan_note INFO "$module: proveedor=$status; paquetes=${resolved_packages[$module]:-ninguno}; dependencias=${DOTFILES_MODULE_DEPENDENCIES[$module]:-ninguna}"
        if [[ "${resolved_states[$module]}" == pending ]]; then
            dotfiles_plan_note BLOQUEO "$module: proveedor pendiente. ${resolved_reasons[$module]}"
        elif [[ -n "${resolved_reasons[$module]}" ]]; then
            dotfiles_plan_note INFO "${resolved_reasons[$module]}"
        fi
        for name in ${resolved_packages[$module]}; do
            [[ ! ${seen[$name]+yes} ]] || continue
            seen[$name]=1
            dotfiles_packages_status "$name"
            case "$DOTFILES_PACKAGE_STATUS" in
                installed) status=installed ;;
                missing) status="no registrado como instalado/satisfecho" ;;
                incomplete) status="instalacion nativa incompleta" ;;
                *) status="estado de instalacion desconocido" ;;
            esac
            version="$DOTFILES_PACKAGE_VERSION"
            candidate="${DOTFILES_PACKAGE_CANDIDATES[$name]:-}"
            if [[ "$status" == installed ]]; then
                dotfiles_plan_note OK "Paquete $name: instalado/satisfecho ${version:-por proveedor}; candidato local=${candidate:-desconocido}"
            elif [[ -n "$candidate" ]]; then
                dotfiles_plan_note PREVISTO "Paquete $name: $status; candidato local=$candidate (sin validar dependencias transitivas)"
            elif [[ "${DOTFILES_PACKAGE_CANDIDATE_STATE[$name]:-unknown}" == none ]]; then
                dotfiles_plan_note AVISO "Paquete $name: $status; sin candidato local (policy informa none). Revisa indices/repositorios con Workstation; no se afirma que no exista."
            else
                dotfiles_plan_note AVISO "Paquete $name: $status; candidato desconocido en indices locales. Revisa repositorios/indices con Workstation (Universe en Noble); no se afirma que no exista."
            fi
        done
        for command in ${resolved_commands[$module]}; do
            fallback=""
            if [[ "$command" == *:* ]]; then fallback="${command#*:}"; command="${command%%:*}"; fi
            path="$(type -P "$command" || true)"
            if [[ -z "$path" && -n "$fallback" && -x "$fallback" ]]; then path="$fallback"; fi
            if [[ "$command" == fd && -z "$path" ]]; then
                path="$(type -P fdfind || true)"
                if [[ -n "$path" ]]; then
                    dotfiles_plan_note PREVISTO "fd: disponible como fdfind ($path); base crea el enlace de compatibilidad."
                    continue
                fi
            fi
            if [[ -n "$path" ]]; then
                dotfiles_plan_note OK "Comando $command: $path (no ejecutado)"
            else
                dotfiles_plan_note PREVISTO "Comando $command: ausente; comprobar al aplicar su proveedor."
            fi
        done
    done
    dotfiles_providers_preflight
    dotfiles_plan_note INFO "Iosevka Nerd Font $NERD_FONT_VERSION (Iosevka.tar.xz); Zsh fijado por commit; registro Mason fijado para preparacion explicita, dependencias transitivas no congeladas; sin consulta de red."
    if [[ -f "$DOTFILES_STATE_DIR/mason.inventory.tsv" && ! -L "$DOTFILES_STATE_DIR/mason.inventory.tsv" ]]; then
        dotfiles_plan_note INFO "Ultimo inventario Mason de preparacion explicita: $DOTFILES_STATE_DIR/mason.inventory.tsv (no certifica estado actual)."
    fi
    path="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/IosevkaNerdFont/.version"
    if [[ -f "$path" && ! -L "$path" && -r "$path" ]]; then
        font_marker=""
        IFS= read -r font_marker < "$path" || true
        if [[ "$font_marker" =~ ^v?[0-9]+(\.[0-9]+)+$ ]]; then
            dotfiles_plan_note INFO "Fuente: version declarada en .version=$font_marker (no verifica los archivos de fuentes)."
        fi
    fi
    dotfiles_plan_note AVISO "Bibliotecas dinamicas, runtimes y versiones de herramientas externas sin metadatos nativos requieren validacion funcional posterior."
    for module in docker apache ssh; do
        if dotfiles_module_enabled "$module"; then
            dotfiles_plan_note AVISO "$module: el instalador existente puede modificar repositorios o servicios; acuerda su ejecucion con Workstation. Plan no los modifica."
        fi
    done
}

dotfiles_plan() {
    local migrate_state="$1" change_shell="$2"
    shift 2
    local message module variable platform_ok=0 state_ok=0
    local -a core=() historical=()
    dotfiles_plan_reset 1
    DOTFILES_UPDATE=0
    log "Plan de install (solo lectura; no certifica instalacion funcional)"
    if (( EUID == 0 )) && [[ "${DOTFILES_ALLOW_ROOT:-0}" != 1 ]]; then
        dotfiles_plan_note BLOQUEO "Ejecuta dotfiles como usuario normal, sin sudo."
    else
        dotfiles_plan_note OK "Usuario UID=$EUID"
    fi
    if dotfiles_platform_detect; then
        dotfiles_platform_report
        dotfiles_plan_note INFO "Codename: ${DOTFILES_PLATFORM_VERSION_CODENAME:-${DOTFILES_PLATFORM_UBUNTU_CODENAME:-desconocido}}"
        dotfiles_platform_requirements plan
        for message in "${DOTFILES_PLATFORM_BLOCKERS[@]}"; do dotfiles_plan_note BLOQUEO "$message"; done
        if (( ${#DOTFILES_PLATFORM_BLOCKERS[@]} == 0 )); then
            dotfiles_plan_note OK "Plataforma reconocida y requisitos minimos satisfechos; no certificada funcionalmente."
        fi
        case "$DOTFILES_PLATFORM_ID" in
            ubuntu)
                if [[ "$DOTFILES_PLATFORM_VERSION" == 24.04 &&
                      "${DOTFILES_PLATFORM_VERSION_CODENAME:-noble}" == noble ]]; then
                    dotfiles_plan_note INFO "Referencia principal: Ubuntu Noble (24.04 LTS)."
                else
                    dotfiles_plan_note AVISO "Ubuntu reconocido, pero fuera de la referencia Noble comprobada documentalmente."
                fi ;;
            debian)
                if [[ "$DOTFILES_PLATFORM_VERSION" != 12 && "$DOTFILES_PLATFORM_VERSION" != 13 ]]; then
                    dotfiles_plan_note AVISO "Debian reconocido; esta version no se ha evaluado en la auditoria de proveedores."
                fi ;;
        esac
        if [[ "$DOTFILES_PLATFORM_PACKAGE_FAMILY" != unknown ]]; then platform_ok=1; fi
    else
        dotfiles_plan_note BLOQUEO "$DOTFILES_PLATFORM_ERROR"
    fi
    dotfiles_plan_repository
    for module in "${DOTFILES_MODULES[@]}"; do
        if [[ "${DOTFILES_MODULE_KIND[$module]}" == core ]]; then core+=("$module"); fi
    done
    dotfiles_plan_note INFO "Obligatorios: ${core[*]}"
    if message="$(dotfiles_vlsi_release_report 2>&1)"; then
        printf '%s\n' "$message"
    else
        dotfiles_plan_note BLOQUEO "${message:-Contrato VLSI invalido.}"
    fi
    dotfiles_plan_note INFO "Opcionales solicitados: ${*:-ninguno}"
    dotfiles_plan_note INFO "GNOME: capacidad grafica independiente de Core; perfil grafico no implementado. No se comprueba la sesion ni sus herramientas."
    if dotfiles_plan_validate dotfiles_state_load; then
        dotfiles_state_load
        state_ok=1
        for module in riscv docker apache ssh avr stm32; do
            variable="DOTFILES_WITH_${module^^}"
            if [[ "${!variable}" == 1 ]]; then historical+=("$module"); fi
        done
        dotfiles_plan_note INFO "Selecciones persistentes: ${historical[*]:-ninguna}"
        dotfiles_plan_note INFO "$(dotfiles_state_gnome_summary)"
        dotfiles_plan_note INFO "Estado: $DOTFILES_STATE_FILE; aplicado=${DOTFILES_APPLIED_COMMIT:-ninguno}; pendiente=${DOTFILES_PENDING_COMMIT:-ninguno}"
        if [[ -n "$DOTFILES_PENDING_COMMIT" ]]; then
            dotfiles_plan_note AVISO "Hay una instalacion pendiente; revisa y reintenta la revision compatible."
        fi
        if [[ -n "$DOTFILES_PLAN_HEAD" ]]; then
            if (( migrate_state )); then
                if (dotfiles_state_guard "$DOTFILES_PLAN_HEAD") >/dev/null 2>&1; then
                    dotfiles_plan_note OK "El historial del estado ya es compatible."
                else
                    dotfiles_plan_note AVISO "Migracion explicita prevista por --migrate-state; plan no crea respaldo ni escribe estado."
                fi
            else
                dotfiles_plan_validate dotfiles_state_guard "$DOTFILES_PLAN_HEAD" || true
            fi
        fi
        dotfiles_modules_request "$@"
        dotfiles_plan_note INFO "Seleccion efectiva: ${DOTFILES_SELECTED_MODULES[*]}"
        if (( DOTFILES_WITH_STM32 )); then
            dotfiles_plan_note INFO "STM32: seleccion conservada para su rama independiente."
        fi
        dotfiles_plan_paths
        if (( platform_ok )); then dotfiles_plan_packages; fi
    else
        dotfiles_plan_note AVISO "Seleccion efectiva y proveedores no determinables con estado invalido; no se sustituyo por valores vacios."
        dotfiles_plan_note INFO "Estado historico GNOME: desconocido (estado invalido)."
    fi
    if (( change_shell )); then
        if command -v chsh >/dev/null 2>&1; then
            dotfiles_plan_note AVISO "Cambio de shell solicitado: se preve chsh en install; plan no lo ejecuta."
        else
            dotfiles_plan_note BLOQUEO "Falta chsh para --change-shell."
        fi
    fi
    if (( ! state_ok )); then dotfiles_plan_note INFO "HOME=$HOME; XDG y destinos pendientes de revisar al resolver el estado."; fi
    log "Dictamen: $DOTFILES_PLAN_OK satisfechos, $DOTFILES_PLAN_WARNINGS avisos, $DOTFILES_PLAN_BLOCKS bloqueos."
    if (( DOTFILES_PLAN_BLOCKS )); then
        log "No aplicar install hasta resolver los bloqueos. Plan no aplico cambios."
        return 0
    fi
    log "Sin bloqueos comprobados. Revisa avisos y valida requisitos desconocidos; plan no aplico cambios."
}
