#!/usr/bin/env bash
# GUTS Dotfiles: fachada de paquetes; requiere lib/common.sh.
# Cargarla solo define funciones, sin detectar el sistema ni instalar paquetes.

source "$DOTFILES_ROOT/lib/platform.sh"
source "$DOTFILES_ROOT/lib/packages/apt.sh"
# Recibe nombres APT sin traducirlos ni elegir módulos.
dotfiles_packages_install() {
    dotfiles_platform_require_supported
    dotfiles_packages_apt_install "$@"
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
    dotfiles_platform_require_supported
    DOTFILES_RESOLVED_COMMANDS="${DOTFILES_MODULE_COMMANDS[$name]}"
    read -r -a DOTFILES_RESOLVED_PACKAGES <<< "${DOTFILES_MODULE_PACKAGES[$name]}"
    DOTFILES_RESOLVED_STATE=none
    if (( ${#DOTFILES_RESOLVED_PACKAGES[@]} > 0 )); then DOTFILES_RESOLVED_STATE=native; fi
    if dotfiles_vlsi_gate "$name"; then
        DOTFILES_RESOLVED_STATE=pending
        DOTFILES_RESOLVED_REASON="$DOTFILES_VLSI_GATE_REASON"
    fi
}

dotfiles_packages_install_module() {
    local name="${1:-}"
    dotfiles_packages_resolve_module "$name"
    case "$DOTFILES_RESOLVED_STATE" in
        pending) die "Modulo pendiente: $name. $DOTFILES_RESOLVED_REASON" ;;
        none) return 0 ;;
        native) dotfiles_packages_apt_install "${DOTFILES_RESOLVED_PACKAGES[@]}" ;;
    esac
}

# Consultas de solo lectura para plan. No se llama a las rutas de instalacion
# ni se crean los marcadores de APT. Un indice local incompleto no demuestra
# que un paquete no exista.
dotfiles_packages_status() {
    local package="$1" output status version code
    DOTFILES_PACKAGE_STATUS=unknown
    DOTFILES_PACKAGE_VERSION=""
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
    fi
}

# Una sola lectura de apt-cache para todo el plan; desactivar ambos caches en
# disco.
# shellcheck disable=SC2034 # Resultados consumidos por lib/plan.sh.
dotfiles_packages_candidates() {
    local output line package=""
    declare -gA DOTFILES_PACKAGE_CANDIDATES=() DOTFILES_PACKAGE_CANDIDATE_STATE=()
    (( $# )) || return 0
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
    done <<< "$output"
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
    output="$(LC_ALL=C dpkg-query -S -- "$target" 2>/dev/null)" || return 0
    [[ "$output" != *$'\n'* ]] || return 0
    [[ "$output" == "$package: $target" || "$output" == "$package:"*": $target" ]] || return 0
    dotfiles_packages_status "$package"
    [[ "$DOTFILES_PACKAGE_STATUS" == installed && -n "$DOTFILES_PACKAGE_VERSION" ]] || return 0
    DOTFILES_BINARY_PACKAGE_VERSION="$DOTFILES_PACKAGE_VERSION"
    DOTFILES_BINARY_VERSION="$(dotfiles_packages_upstream_version "$DOTFILES_PACKAGE_VERSION" || true)"
}
