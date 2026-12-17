#!/usr/bin/env bash

# Tablas compartidas con la CLI, los instaladores APT y doctor.
# shellcheck disable=SC2034

# El orden del manifiesto resuelve las dependencias sin un planificador adicional.
dotfiles_modules_load() {
    local name kind dependencies commands packages installer extra dependency
    DOTFILES_MODULES=()
    declare -gA DOTFILES_MODULE_KIND=() DOTFILES_MODULE_DEPENDENCIES=() DOTFILES_MODULE_COMMANDS=() DOTFILES_MODULE_PACKAGES=() DOTFILES_MODULE_INSTALLER=()
    while IFS='|' read -r name kind dependencies commands packages installer extra || [[ -n "$name" ]]; do
        [[ -n "$name" && "$name" != \#* ]] || continue
        [[ "$name" =~ ^[a-z][a-z0-9-]*$ && -z "$extra" && ! ${DOTFILES_MODULE_KIND[$name]+yes} ]] || die "Módulo inválido o duplicado: $name"
        [[ "$kind" == core || "$kind" == optional || "$kind" == gnome || "$kind" == deferred || "$kind" == experimental ]] || die "Selección de módulo inválida: $name"
        [[ "$kind" != optional || "$name" =~ ^[a-z]+$ ]] || die "Nombre opcional inválido: $name"
        installer="${installer:-script}"
        case "$installer" in
            script)
                [[ -f "$DOTFILES_ROOT/setup/modules/$name.sh" ]] || die "Falta el instalador del módulo: $name" ;;
            apt|apt+artifact) [[ -n "$packages" ]] || die "Faltan los paquetes APT del módulo: $name" ;;
            artifact) [[ -z "$packages" ]] || die "El módulo $name requiere apt+artifact." ;;
            *) die "Instalador inválido para $name: $installer" ;;
        esac
        for dependency in $dependencies; do
            [[ ${DOTFILES_MODULE_KIND[$dependency]+yes} ]] || die "Dependencia desconocida o fuera de orden: $name necesita $dependency"
        done
        DOTFILES_MODULES+=("$name")
        DOTFILES_MODULE_KIND[$name]="$kind"
        DOTFILES_MODULE_DEPENDENCIES[$name]="$dependencies"
        DOTFILES_MODULE_COMMANDS[$name]="$commands"
        DOTFILES_MODULE_PACKAGES[$name]="$packages"
        DOTFILES_MODULE_INSTALLER[$name]="$installer"
    done < "$DOTFILES_ROOT/setup/modules.conf"
    (( ${#DOTFILES_MODULES[@]} > 0 )) || die "El manifiesto de módulos está vacío."
}

dotfiles_module_enabled() {
    local name="$1" variable
    case "${DOTFILES_MODULE_KIND[$name]:-}" in
        core) return 0 ;;
        # Desktop reservado, capacidades diferidas e infraestructura experimental:
        # fuera de la seleccion Core, sin activacion por flags ni estado historico.
        gnome|deferred|experimental) return 1 ;;
        optional)
            variable="DOTFILES_WITH_${name^^}"
            [[ "${!variable:-0}" == 1 ]] ;;
        *) return 1 ;;
    esac
}

dotfiles_modules_select() {
    local name dependency
    DOTFILES_SELECTED_MODULES=()
    for name in "${DOTFILES_MODULES[@]}"; do
        dotfiles_module_enabled "$name" || continue
        for dependency in ${DOTFILES_MODULE_DEPENDENCIES[$name]}; do
            dotfiles_module_enabled "$dependency" || die "El módulo $name requiere $dependency."
        done
        DOTFILES_SELECTED_MODULES+=("$name")
    done
    export DOTFILES_NVIM_MODULES="${DOTFILES_SELECTED_MODULES[*]}"
}

# Aplicar solicitudes en memoria sin alterar el estado historico de GNOME.
dotfiles_modules_request() {
    local module
    for module in "$@"; do
        [[ "$module" =~ ^[a-z]+$ && "${DOTFILES_MODULE_KIND[$module]:-}" == optional ]] ||
            die "Modulo opcional desconocido: $module"
        printf -v "DOTFILES_WITH_${module^^}" '%s' 1
    done
    dotfiles_modules_select
}

dotfiles_module_install() {
    local module="$1"
    case "${DOTFILES_MODULE_INSTALLER[$module]:-}" in
        script) bash "$DOTFILES_ROOT/setup/modules/$module.sh" ;;
        apt) dotfiles_packages_install_module "$module" ;;
        artifact) dotfiles_artifact_install "$module" ;;
        apt+artifact) dotfiles_packages_install_module "$module" && dotfiles_artifact_install "$module" ;;
        *) die "No hay instalador para $module." ;;
    esac
}

dotfiles_modules_load
