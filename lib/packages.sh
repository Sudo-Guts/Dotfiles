#!/usr/bin/env bash
# GUTS Dotfiles: fachada de paquetes; requiere lib/common.sh.
# Cargarla solo define funciones, sin detectar el sistema ni instalar paquetes.

source "$DOTFILES_ROOT/lib/platform.sh"
source "$DOTFILES_ROOT/lib/packages/apt.sh"
source "$DOTFILES_ROOT/lib/packages/pacman.sh"

# Valida el backend con la deteccion central, sin confiar en datos del entorno.
# Un backend esperado protege las llamadas historicas con nombres APT.
# common.sh pasa apt; los clientes genericos no necesitan argumento.
# shellcheck disable=SC2120
dotfiles_packages_require_backend() {
    dotfiles_platform_detect || die "$DOTFILES_PLATFORM_ERROR"
    case "$DOTFILES_PLATFORM_PACKAGE_FAMILY" in
        apt|pacman) ;;
        *) die "Sin backend de paquetes para ID=$DOTFILES_PLATFORM_ID; distribucion no soportada." ;;
    esac
    if [[ -n "${1:-}" && "$1" != "$DOTFILES_PLATFORM_PACKAGE_FAMILY" ]]; then
        die "apt_install requiere APT; no se envian nombres APT a Pacman. Usa dotfiles_packages_install_module para resolver un modulo."
    fi
}

# Recibe nombres nativos del backend, sin traducir paquetes ni elegir modulos.
# Propaga errores del gestor; una solicitud vacia no refresca ni instala.
dotfiles_packages_install() {
    dotfiles_packages_require_backend
    case "$DOTFILES_PLATFORM_PACKAGE_FAMILY" in
        apt) dotfiles_packages_apt_install "$@" ;;
        pacman) dotfiles_packages_pacman_install "$@" ;;
    esac
}

# Datos de Arch, sin ejecutar el archivo ni duplicar seleccion o dependencias.
dotfiles_packages_arch_load() {
    local line separators name state packages commands reason package command
    local -a package_list=() command_list=()
    local file="$DOTFILES_ROOT/setup/packages/arch.conf"
    [[ -f "$file" && -r "$file" ]] || die "Falta el catalogo de paquetes Arch: $file"
    declare -gA DOTFILES_ARCH_PACKAGE_STATE=() DOTFILES_ARCH_PACKAGES=() DOTFILES_ARCH_COMMANDS=() DOTFILES_ARCH_REASON=()
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -n "$line" && "$line" != \#* ]] || continue
        separators="${line//[^|]/}"
        [[ ${#separators} == 4 && ! "$line" =~ [[:cntrl:]] ]] || die "Fila Arch mal formada: $line"
        IFS='|' read -r name state packages commands reason <<< "$line"
        [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]] && [[ ${DOTFILES_MODULE_KIND[$name]+yes} ]] || die "Modulo Arch desconocido: $name"
        [[ ! ${DOTFILES_ARCH_PACKAGE_STATE[$name]+yes} ]] || die "Modulo Arch duplicado: $name"
        case "$state" in
            native) [[ -n "${packages// /}" ]] || die "Paquetes Arch obligatorios no definidos: $name" ;;
            none) [[ -z "$packages" && -n "${reason// /}" ]] || die "Modulo Arch sin paquetes requiere mecanismo explicito: $name" ;;
            pending) [[ -n "${reason// /}" ]] || die "Modulo Arch pendiente sin motivo: $name" ;;
            *) die "Estado de paquetes Arch invalido: $name ($state)" ;;
        esac
        read -r -a package_list <<< "$packages"
        read -r -a command_list <<< "$commands"
        for package in "${package_list[@]}"; do
            [[ "$package" =~ ^[a-zA-Z0-9@_+][a-zA-Z0-9@._+-]*$ ]] || die "Paquete Arch invalido: $name ($package)"
        done
        for command in "${command_list[@]}"; do
            [[ "$command" =~ ^[a-zA-Z0-9_+.-]+(:/[a-zA-Z0-9_+./-]+)?$ ]] || die "Comando Arch invalido: $name ($command)"
        done
        DOTFILES_ARCH_PACKAGE_STATE[$name]="$state"
        DOTFILES_ARCH_PACKAGES[$name]="$packages"
        DOTFILES_ARCH_COMMANDS[$name]="$commands"
        DOTFILES_ARCH_REASON[$name]="$reason"
    done < "$file"
}

# Gate de capacidades fisicas no validadas, independiente de la seleccion Core. Solo datos del repositorio.
dotfiles_vlsi_gate() {
    local module="$1" row name status reason extra
    case "$module" in openroad|vlsi-signoff) ;; *) return 1 ;; esac
    row="$(grep "^$module|" "$DOTFILES_ROOT/setup/vlsi-gates.conf")" || die "Falta decision VLSI para $module."
    [[ "$row" != *$'\n'* ]] || die "Decision VLSI duplicada: $module."
    IFS='|' read -r name status reason extra <<< "$row"
    [[ "$name" == "$module" && "$status" == pending && -n "$reason" && -z "$extra" ]] || die "Decision VLSI invalida: $module."
    DOTFILES_VLSI_GATE_REASON="$reason"
}

# La entrega instala Core sin ejecutar los módulos físicos diferidos.
# Leer los gates incluso cuando no se seleccionan; una decision ausente o
# invalida sigue siendo un error de contrato, no una aprobacion implicita.
dotfiles_vlsi_release_report() {
    local module tool binary
    for module in openroad vlsi-signoff; do
        [[ "${DOTFILES_MODULE_KIND[$module]:-}" == deferred ]] ||
            die "Contrato de entrega invalido: $module debe estar diferido."
        dotfiles_vlsi_gate "$module" || die "Falta gate fisico: $module."
        case "$module" in
            openroad)
                log "[DIFERIDO] openroad: OpenROAD/OpenSTA no se instalan ni certifican en esta entrega. $DOTFILES_VLSI_GATE_REASON"
                for tool in openroad sta; do
                    binary="$(type -P "$tool" || true)"
                    log "$tool: ${binary:-ausente en PATH} (sin proveedor validado; no ejecutado)"
                done ;;
            vlsi-signoff)
                log "[PENDIENTE DE VALIDACION] vlsi-signoff: $DOTFILES_VLSI_GATE_REASON" ;;
        esac
    done
    [[ "${DOTFILES_MODULE_KIND[orfs]:-}" == experimental ]] ||
        die "Contrato de entrega invalido: ORFS debe ser experimental."
    log "[EXPERIMENTAL] orfs: fuera de Core; no se instala, actualiza ni retira una copia anterior."
    log "Los gates fisicos siguen activos. Core instalado no equivale a RTL-to-GDSII validado."
}

# Resultados de resolucion para instaladores y doctor; nunca instala ni activa
# opcionales. El grafo y la seleccion siguen perteneciendo a lib/modules.sh.
# shellcheck disable=SC2034
dotfiles_packages_resolve_module() {
    local name="${1:-}"
    DOTFILES_RESOLVED_PACKAGES=()
    DOTFILES_RESOLVED_COMMANDS=""
    DOTFILES_RESOLVED_STATE=""
    DOTFILES_RESOLVED_REASON=""
    if ! declare -p DOTFILES_MODULE_PACKAGES >/dev/null 2>&1; then
        source "$DOTFILES_ROOT/lib/modules.sh"
    fi
    [[ "$name" =~ ^[a-z][a-z0-9-]*$ && ${DOTFILES_MODULE_PACKAGES[$name]+yes} ]] || die "Modulo de paquetes desconocido: $name"
    dotfiles_packages_require_backend
    DOTFILES_RESOLVED_COMMANDS="${DOTFILES_MODULE_COMMANDS[$name]}"
    if [[ "$DOTFILES_PLATFORM_PACKAGE_FAMILY" == apt ]]; then
        read -r -a DOTFILES_RESOLVED_PACKAGES <<< "${DOTFILES_MODULE_PACKAGES[$name]}"
        if [[ "$name" == vscode || "$name" == zen ]]; then
            if [[ "$DOTFILES_PLATFORM_VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]] &&
               [[ "$DOTFILES_PLATFORM_ID" == ubuntu && "${DOTFILES_PLATFORM_VERSION%%.*}" -ge 24 ||
                  "$DOTFILES_PLATFORM_ID" == debian && "${DOTFILES_PLATFORM_VERSION%%.*}" -ge 13 ]]; then
                local i
                for i in "${!DOTFILES_RESOLVED_PACKAGES[@]}"; do
                    case "${DOTFILES_RESOLVED_PACKAGES[i]}" in
                        libgtk-3-0|libasound2) DOTFILES_RESOLVED_PACKAGES[i]+="t64" ;;
                    esac
                done
            fi
        fi
        DOTFILES_RESOLVED_STATE=none
        if (( ${#DOTFILES_RESOLVED_PACKAGES[@]} > 0 )); then DOTFILES_RESOLVED_STATE=native; fi
    else
        if ! declare -p DOTFILES_ARCH_PACKAGE_STATE >/dev/null 2>&1; then
            dotfiles_packages_arch_load
        fi
        [[ ${DOTFILES_ARCH_PACKAGE_STATE[$name]+yes} ]] || die "Modulo sin entrada Arch: $name"
        read -r -a DOTFILES_RESOLVED_PACKAGES <<< "${DOTFILES_ARCH_PACKAGES[$name]}"
        DOTFILES_RESOLVED_STATE="${DOTFILES_ARCH_PACKAGE_STATE[$name]}"
        DOTFILES_RESOLVED_COMMANDS="${DOTFILES_ARCH_COMMANDS[$name]:-$DOTFILES_RESOLVED_COMMANDS}"
        DOTFILES_RESOLVED_REASON="${DOTFILES_ARCH_REASON[$name]}"
    fi
    if dotfiles_vlsi_gate "$name"; then
        DOTFILES_RESOLVED_STATE=pending
        DOTFILES_RESOLVED_REASON="$DOTFILES_VLSI_GATE_REASON"
    fi
}

dotfiles_packages_install_module() {
    local name="${1:-}"
    dotfiles_packages_resolve_module "$name"
    case "$DOTFILES_RESOLVED_STATE" in
        pending) die "Modulo Arch pendiente: $name. $DOTFILES_RESOLVED_REASON" ;;
        none) return 0 ;;
        native) dotfiles_packages_install "${DOTFILES_RESOLVED_PACKAGES[@]}" ;;
    esac
}

# Consultas de solo lectura para plan. No se llama a las rutas de instalacion
# ni se crean los marcadores de APT. Un indice local incompleto no demuestra
# que un paquete no exista.
dotfiles_packages_status() {
    local package="$1" output status version code
    DOTFILES_PACKAGE_STATUS=unknown
    DOTFILES_PACKAGE_VERSION=""
    case "$DOTFILES_PLATFORM_PACKAGE_FAMILY" in
        apt)
            command -v dpkg-query >/dev/null 2>&1 || return 0
            if output="$(LC_ALL=C dpkg-query -W -f='${Status}\t${Version}\n' -- "$package" 2>/dev/null)"; then
                IFS=$'\t' read -r status version <<< "$output"
                [[ -n "$status" && "$output" != *$'\n'* ]] || return 0
                DOTFILES_PACKAGE_VERSION="$version"
                case "$status" in
                    'install ok installed') DOTFILES_PACKAGE_STATUS=installed ;;
                    *) DOTFILES_PACKAGE_STATUS=incomplete ;;
                esac
            else
                code=$?
                if (( code == 1 )); then DOTFILES_PACKAGE_STATUS=missing; fi
            fi ;;
        pacman)
            command -v pacman >/dev/null 2>&1 || return 0
            if output="$(LC_ALL=C pacman -T -- "$package" 2>/dev/null)"; then
                [[ -z "$output" ]] || return 0
                DOTFILES_PACKAGE_STATUS=installed
                if output="$(LC_ALL=C pacman -Q -- "$package" 2>/dev/null)"; then
                    read -r status version <<< "$output"
                    if [[ "$status" == "$package" && "$output" != *$'\n'* ]]; then
                        DOTFILES_PACKAGE_VERSION="$version"
                    fi
                fi
            else
                code=$?
                if [[ "$code" == 127 && "$output" == "$package" ]]; then
                    DOTFILES_PACKAGE_STATUS=missing
                fi
            fi ;;
    esac
}

# Una sola lectura de apt-cache para todo el plan; desactivar ambos caches en
# disco. Pacman -Si consulta exclusivamente las bases locales de sincronizacion.
# shellcheck disable=SC2034 # Resultados consumidos por lib/plan.sh.
dotfiles_packages_candidates() {
    local output line package="" name
    declare -gA DOTFILES_PACKAGE_CANDIDATES=() DOTFILES_PACKAGE_CANDIDATE_STATE=()
    (( $# )) || return 0
    case "$DOTFILES_PLATFORM_PACKAGE_FAMILY" in
        apt)
            command -v apt-cache >/dev/null 2>&1 || return 0
            output="$(LC_ALL=C apt-cache -o Dir::Cache::pkgcache= -o Dir::Cache::srcpkgcache= policy -- "$@" 2>/dev/null)" || return 0
            while IFS= read -r line; do
                if [[ "$line" =~ ^([a-zA-Z0-9.+-]+)(:[a-zA-Z0-9-]+)?:$ ]]; then
                    package="${BASH_REMATCH[1]}"
                elif [[ -n "$package" && "$line" =~ ^[[:space:]]+Candidate:[[:space:]]+([^[:space:]]+)$ ]]; then
                    if [[ "${BASH_REMATCH[1]}" == '(none)' ]]; then
                        DOTFILES_PACKAGE_CANDIDATE_STATE["$package"]=none
                    else
                        DOTFILES_PACKAGE_CANDIDATES["$package"]="${BASH_REMATCH[1]}"
                        DOTFILES_PACKAGE_CANDIDATE_STATE["$package"]=available
                    fi
                    package=""
                fi
            done <<< "$output" ;;
        pacman)
            command -v pacman >/dev/null 2>&1 || return 0
            for name in "$@"; do
                output="$(LC_ALL=C pacman -Si -- "$name" 2>/dev/null)" || continue
                while IFS= read -r line; do
                    if [[ "$line" =~ ^Version[[:space:]]*:[[:space:]]+([^[:space:]]+)$ ]]; then
                        DOTFILES_PACKAGE_CANDIDATES["$name"]="${BASH_REMATCH[1]}"
                        DOTFILES_PACKAGE_CANDIDATE_STATE["$name"]=available
                        break
                    fi
                done <<< "$output"
            done ;;
    esac
    return 0
}

# Version upstream deducible de una version estable del paquete nativo.
# No adivinar versiones pre-release u otros formatos ambiguos.
dotfiles_packages_upstream_version() {
    local version="${1#*:}"
    version="${version%-*}"
    version="${version%%+*}"
    [[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]] || return 1
    printf '%s\n' "$version"
}

# No ejecutar binarios encontrados en PATH (ni siquiera --version).
# Solo asociar la version de un paquete instalado si su base registra la
# ruta real. Es metadato del paquete, no una verificacion de los bytes.
# shellcheck disable=SC2034 # Resultados consumidos por lib/plan.sh.
dotfiles_packages_binary_version() {
    local binary="$1" package="$2" target output
    DOTFILES_BINARY_VERSION=""
    DOTFILES_BINARY_PACKAGE_VERSION=""
    [[ -n "$binary" && -n "$package" ]] || return 0
    target="$(realpath -e -- "$binary" 2>/dev/null)" || return 0
    case "$DOTFILES_PLATFORM_PACKAGE_FAMILY" in
        apt)
            output="$(LC_ALL=C dpkg-query -S -- "$target" 2>/dev/null)" || return 0
            [[ "$output" != *$'\n'* ]] || return 0
            [[ "$output" == "$package: $target" || "$output" == "$package:"*": $target" ]] || return 0 ;;
        pacman)
            output="$(LC_ALL=C pacman -Qoq -- "$target" 2>/dev/null)" || return 0
            [[ "$output" == "$package" ]] || return 0 ;;
        *) return 0 ;;
    esac
    dotfiles_packages_status "$package"
    [[ "$DOTFILES_PACKAGE_STATUS" == installed && -n "$DOTFILES_PACKAGE_VERSION" ]] || return 0
    DOTFILES_BINARY_PACKAGE_VERSION="$DOTFILES_PACKAGE_VERSION"
    DOTFILES_BINARY_VERSION="$(dotfiles_packages_upstream_version "$DOTFILES_PACKAGE_VERSION" || true)"
}
