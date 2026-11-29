#!/usr/bin/env bash
# C5: revisiones Git declaradas, sin pull mutable ni sustitucion de repos ajenos.
dotfiles_zsh_catalog() {
    local name url sha extra row i=0
    local -a expected=(ohmyzsh zsh-autosuggestions zsh-history-substring-search zsh-syntax-highlighting)
    DOTFILES_ZSH_NAMES=(); DOTFILES_ZSH_URLS=(); DOTFILES_ZSH_SHAS=()
    [[ -r "$DOTFILES_ROOT/setup/zsh-revisions.conf" ]] || die "Falta catalogo de Zsh."
    while IFS='|' read -r name url sha extra; do
        [[ -n "$name" && "$name" != \#* ]] || continue
        [[ "$i" -lt "${#expected[@]}" && "$name" == "${expected[i]}" &&
           "$sha" =~ ^[a-f0-9]{40}$ && -z "$extra" ]] || die "Entrada de Zsh invalida: $name"
        if [[ "$name" == ohmyzsh ]]; then row=https://github.com/ohmyzsh/ohmyzsh.git
        else row="https://github.com/zsh-users/$name.git"; fi
        [[ "$url" == "$row" ]] || die "Origen Zsh no aprobado: $name"
        DOTFILES_ZSH_NAMES+=("$name"); DOTFILES_ZSH_URLS+=("$url"); DOTFILES_ZSH_SHAS+=("$sha")
        i=$((i + 1))
    done < "$DOTFILES_ROOT/setup/zsh-revisions.conf"
    (( i == 4 )) || die "Catalogo Zsh incompleto."
}

dotfiles_zsh_paths() {
    local root="${ZSH:-$HOME/.oh-my-zsh}" custom i path destination
    custom="${ZSH_CUSTOM:-$root/custom}"
    dotfiles_links_validate_paths 0
    DOTFILES_ZSH_PATHS=("$root" "$custom/plugins/zsh-autosuggestions" "$custom/plugins/zsh-history-substring-search" "$custom/plugins/zsh-syntax-highlighting")
    for i in "${!DOTFILES_ZSH_PATHS[@]}"; do
        path="$(dotfiles_checked_destination "${DOTFILES_ZSH_PATHS[i]}" 1)" || die "Ruta Zsh incompatible."
        [[ "$path" != "$DOTFILES_ARTIFACT_ROOT" && "$path" != "$DOTFILES_ARTIFACT_ROOT/"* &&
           "$DOTFILES_ARTIFACT_ROOT" != "$path/"* ]] || die "Destino Zsh superpuesto a artefactos."
        for destination in "${DOTFILES_LINK_EFFECTIVE[@]}" "${DOTFILES_ARTIFACT_DESTINATIONS[@]}"; do
            [[ "$path" != "$destination" && "$path" != "$destination/"* && "$destination" != "$path/"* ]] ||
                die "Destino Zsh superpuesto: $path"
        done
        [[ ! -L "$path" && ( ! -e "$path" || -d "$path" ) ]] || die "Destino Zsh ajeno: $path"
        dotfiles_path_owner "$path"
        dotfiles_path_writable_dir "$(dirname -- "$path")"
        DOTFILES_ZSH_PATHS[i]="$path"
    done
    for i in 1 2 3; do
        path="${DOTFILES_ZSH_PATHS[i]}"
        [[ "$path" != "${DOTFILES_ZSH_PATHS[0]}" && "${DOTFILES_ZSH_PATHS[0]}" != "$path/"* ]] ||
            die "Raiz Zsh y plugin superpuestos."
    done
}

dotfiles_zsh_git_read() {
    GIT_OPTIONAL_LOCKS=0 GIT_NO_LAZY_FETCH=1 command git -c core.fsmonitor=false -C "$@"
}

dotfiles_zsh_repo_check() {
    local path="$1" expected_url="$2" root remote dirty partial code
    ZSH_HEAD=""
    [[ -e "$path" || -L "$path" ]] || return 0
    [[ -d "$path" && ! -L "$path" && -O "$path" && -d "$path/.git" && ! -L "$path/.git" && -O "$path/.git" ]] ||
        die "Repositorio Zsh ajeno o incompleto: $path"
    root="$(dotfiles_zsh_git_read "$path" rev-parse --show-toplevel 2>/dev/null)" || die "No es un repositorio Zsh: $path"
    [[ "$root" == "$path" ]] || die "Raiz Git distinta: $path"
    remote="$(dotfiles_zsh_git_read "$path" config --local --get-all remote.origin.url 2>/dev/null)" || die "Repositorio Zsh sin origin: $path"
    [[ "$remote" == "$expected_url" || "$remote" == "${expected_url%.git}" ]] || die "Origin Zsh incorrecto: $path"
    if partial="$(dotfiles_zsh_git_read "$path" config --local --get-regexp '^(extensions\.partialclone|remote\..*\.promisor)$' 2>/dev/null)"; then
        [[ -z "$partial" ]] || die "Repositorio Zsh parcial no admitido: $path"
    else
        code=$?
        (( code == 1 )) || die "No se pudo comprobar el tipo de repositorio: $path"
    fi
    ZSH_HEAD="$(dotfiles_zsh_git_read "$path" rev-parse --verify HEAD)" || die "HEAD Zsh invalido: $path"
    [[ "$ZSH_HEAD" =~ ^[a-f0-9]{40}$ ]] || die "HEAD Zsh invalido: $path"
    dirty="$(dotfiles_zsh_git_read "$path" status --porcelain=v1 --untracked-files=all)" || die "No se pudo comprobar $path"
    [[ -z "$dirty" ]] || die "Cambios locales en repositorio Zsh: $path; no se sobrescriben."
}

# Solo lectura incluso con repositorios ya presentes. No resuelve pin remoto.
dotfiles_zsh_preflight() {
    local exact="${1:-0}" i path
    dotfiles_zsh_catalog
    dotfiles_zsh_paths
    for i in "${!DOTFILES_ZSH_NAMES[@]}"; do
        path="${DOTFILES_ZSH_PATHS[i]}"
        dotfiles_zsh_repo_check "$path" "${DOTFILES_ZSH_URLS[i]}"
        log "Zsh ${DOTFILES_ZSH_NAMES[i]}: objetivo=${DOTFILES_ZSH_SHAS[i]}; actual=${ZSH_HEAD:-ausente}; $path"
        if [[ "$exact" == 1 && "$ZSH_HEAD" != "${DOTFILES_ZSH_SHAS[i]}" ]]; then
            die "Revision Zsh pendiente: ${DOTFILES_ZSH_NAMES[i]}; aplica install/update."
        fi
    done
}

dotfiles_zsh_repo_install() (
    local path="$1" url="$2" pin="$3" previous stage="" shallow
    dotfiles_zsh_repo_check "$path" "$url"
    previous="$ZSH_HEAD"
    if [[ "$previous" == "$pin" ]]; then
        log "Zsh revision exacta: $path $pin"
        exit 0
    fi
    if [[ -z "$previous" ]]; then
        dotfiles_checked_destination "$path" 1 >/dev/null || die "Ruta Zsh incompatible."
        mkdir -p -- "$(dirname -- "$path")"
        stage="$(umask 077; mktemp -d -- "$path.stage.XXXXXX")" || die "No se pudo preparar repositorio Zsh."
        trap 'if [[ -n "$stage" ]]; then rm -rf -- "$stage"; fi' EXIT
        command git -C "$stage" init --quiet --template= || die "No se pudo iniciar repositorio Zsh."
        command git -C "$stage" remote add origin "$url"
        command git -C "$stage" fetch --no-tags --depth 1 origin "$pin" || die "No se pudo obtener el pin Zsh."
        command git -C "$stage" -c core.hooksPath=/dev/null checkout --quiet --detach --no-overwrite-ignore "$pin"
        [[ "$(dotfiles_zsh_git_read "$stage" rev-parse HEAD)" == "$pin" ]] || die "Pin Zsh no coincide."
        dotfiles_checked_destination "$path" 1 >/dev/null || die "Ruta Zsh incompatible."
        [[ ! -e "$path" && ! -L "$path" ]] || die "Aparecio un destino Zsh concurrente: $path"
        mv -nT -- "$stage" "$path" || die "No se pudo publicar Zsh."
        [[ ! -e "$stage" ]] || die "Destino Zsh ocupado."
        stage=""
    else
        # Un clon superficial historico puede necesitar historial para probar
        # ascendencia. Nunca retroceder una rama ni descartar commits locales.
        if ! dotfiles_zsh_git_read "$path" cat-file -e "$pin^{commit}" 2>/dev/null ||
           ! dotfiles_zsh_git_read "$path" merge-base --is-ancestor "$previous" "$pin"; then
            shallow="$(dotfiles_zsh_git_read "$path" rev-parse --is-shallow-repository)" || die "Repositorio Zsh ilegible."
            if [[ "$shallow" == true ]]; then
                command git -C "$path" fetch --no-tags --unshallow origin "$pin" || die "No se pudo comprobar historial Zsh."
            else
                command git -C "$path" fetch --no-tags origin "$pin" || die "No se pudo obtener el pin Zsh."
            fi
        fi
        dotfiles_zsh_git_read "$path" merge-base --is-ancestor "$previous" "$pin" ||
            die "Pin Zsh no es avance del HEAD local: $path; se conservan commits."
        dotfiles_zsh_repo_check "$path" "$url"
        [[ "$ZSH_HEAD" == "$previous" ]] || die "HEAD Zsh cambio durante la validacion."
        command git -C "$path" -c core.hooksPath=/dev/null checkout --quiet --detach --no-overwrite-ignore "$pin" ||
            die "Checkout Zsh no aplicable; no se fuerza."
    fi
    dotfiles_zsh_repo_check "$path" "$url"
    [[ "$ZSH_HEAD" == "$pin" ]] || die "No se verifico revision Zsh."
    log "Zsh revision exacta: $path $pin"
)

dotfiles_zsh_install() {
    local i
    dotfiles_state_paths
    dotfiles_zsh_preflight
    dotfiles_state_lock paths
    dotfiles_backups_require_ready
    dotfiles_zsh_preflight
    apt_install_module zsh
    for i in "${!DOTFILES_ZSH_NAMES[@]}"; do
        dotfiles_zsh_repo_install "${DOTFILES_ZSH_PATHS[i]}" "${DOTFILES_ZSH_URLS[i]}" "${DOTFILES_ZSH_SHAS[i]}"
    done
    dotfiles_zsh_preflight 1
}
