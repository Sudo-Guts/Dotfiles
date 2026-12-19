#!/usr/bin/env bash
# C4: catalogo fijado, payloads versionados y activadores del diario C3.
# Solo se escribe tras verificar toda la descarga. No se adopta propiedad
# de instalaciones anteriores por version, nombre de ruta o permisos.
# Los proveedores sin versión configurable usan la versión del catálogo.
# Ambas arquitecturas deben declarar el mismo pin.
dotfiles_artifact_fixed_version() {
    local module="$1" name version selected=""
    [[ -r "$DOTFILES_ROOT/setup/artifacts.conf" ]] || return 1
    while IFS='|' read -r name version _; do
        [[ "$name" == "$module" ]] || continue
        [[ "$version" =~ ^[0-9]+(\.[0-9]+)+(-b)?$ &&
           ( -z "$selected" || "$selected" == "$version" ) ]] || return 1
        selected="$version"
    done < "$DOTFILES_ROOT/setup/artifacts.conf"
    [[ -n "$selected" ]] || return 1
    printf '%s\n' "$selected"
}

dotfiles_font_matches() {
    local family="$1" format='%{family[0]}|%{style[0]}\n'
    shift
    if (( $# )); then
        LC_ALL=C fc-scan --format "$format" "$@"
    else
        LC_ALL=C fc-list --format "$format"
    fi | awk -F '|' -v family="$family" '
        $1 == family { styles[$2] = 1 }
        END { exit !(styles["Regular"] && styles["Bold"] && styles["Italic"]) }
    '
}

dotfiles_font_refresh() {
    local family="$1"
    fc-cache && dotfiles_font_matches "$family" ||
        die "Fontconfig no reconoce los estilos instalados de $family."
}

dotfiles_artifact_contract() {
    ART_MANAGED_ONLY=0
    ART_FONT_FAMILY=""
    case "$1" in
        klayout-python) ART_VERSION="$KLAYOUT_PY_VERSION"; ART_MIN="$KLAYOUT_PY_VERSION"; ART_CMD=""; ART_EXEC=""; ART_MANAGED_ONLY=1 ;;
        orfs) ART_VERSION="$ORFS_VERSION"; ART_MIN="$ORFS_VERSION"; ART_CMD=""; ART_EXEC=""; ART_MANAGED_ONLY=1 ;;
        pdk-gf180|pdk-sky130) ART_VERSION="$PDK_VERSION"; ART_MIN="$PDK_VERSION"; ART_CMD=""; ART_EXEC=""; ART_MANAGED_ONLY=1 ;;
        oss-cad) ART_VERSION="$OSS_CAD_VERSION"; ART_MIN="$OSS_CAD_VERSION"; ART_CMD=""; ART_EXEC=libexec/verilator_bin; ART_MANAGED_ONLY=1 ;;
        nvim) ART_VERSION="$NVIM_VERSION"; ART_MIN="$NVIM_MIN_VERSION"; ART_CMD=nvim; ART_EXEC=bin/nvim ;;
        kitty) ART_VERSION="$KITTY_VERSION"; ART_MIN="$KITTY_MIN_VERSION"; ART_CMD=kitty; ART_EXEC=bin/kitty ;;
        serie) ART_VERSION="$SERIE_VERSION"; ART_MIN="$SERIE_MIN_VERSION"; ART_CMD=serie; ART_EXEC=serie ;;
        treesitter-cli) ART_VERSION="$TREE_SITTER_VERSION"; ART_MIN="$TREE_SITTER_MIN_VERSION"; ART_CMD=tree-sitter; ART_EXEC=tree-sitter ;;
        vscode|zen|typst|tinymist|websocat)
            ART_VERSION="$(dotfiles_artifact_fixed_version "$1")" || return 1
            ART_MIN="$ART_VERSION"
            ART_CMD="$1"; ART_EXEC="$1"
            case "$1" in
                vscode) ART_CMD=code; ART_EXEC=code ;;
                typst|tinymist|websocat) ART_MANAGED_ONLY=1 ;;
            esac ;;
        iosevka|iosevka-aile|iosevka-etoile)
            ART_VERSION="$(dotfiles_artifact_fixed_version "$1")" || return 1
            ART_MIN="$ART_VERSION"; ART_CMD=""
            case "$1" in
                iosevka) ART_FONT_FAMILY=Iosevka; ART_EXEC=Iosevka.ttc ;;
                iosevka-aile) ART_FONT_FAMILY="Iosevka Aile"; ART_EXEC=IosevkaAile.ttc ;;
                iosevka-etoile) ART_FONT_FAMILY="Iosevka Etoile"; ART_EXEC=IosevkaEtoile.ttc ;;
            esac ;;
        fonts) ART_VERSION="$NERD_FONT_VERSION"; ART_MIN="$NERD_FONT_VERSION"; ART_CMD=""; ART_EXEC="" ;;
        *) return 1 ;;
    esac
    ART_VERSION="${ART_VERSION#v}"
}

dotfiles_artifact_url_valid() {
    [[ "$1" == "https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts.git" ||
       "$1" =~ ^https://files\.pythonhosted\.org/packages/[a-f0-9]{2}/[a-f0-9]{2}/[a-f0-9]+/klayout-[0-9.]+-cp312-cp312-manylinux_2_27_x86_64\.manylinux_2_28_x86_64\.whl$ ||
       "$1" =~ ^https://github\.com/[^/]+/[^/]+/releases/download/[^/]+/[^/]+$ ||
       "$1" =~ ^https://vscode\.download\.prss\.microsoft\.com/dbazure/download/stable/[a-f0-9]{40}/code-stable-(x64|arm64)-[0-9]+\.tar\.gz$ ]]
}

dotfiles_artifact_catalog() {
    local module="$1" arch="$2" name version cpu url sha format root glibc size entries bytes extra count=0
    dotfiles_artifact_contract "$module" || return 1
    [[ "$arch" == arm64 ]] && arch=aarch64
    [[ "$arch" == x86_64 || "$arch" == aarch64 ]] || return 1
    ART_ARCH="$arch"
    ART_URL=""; ART_SHA=""; ART_FORMAT=""; ART_STRIP=""; ART_GLIBC=""; ART_SIZE=""; ART_MAX_ENTRIES=""; ART_MAX_BYTES=""
    [[ -r "$DOTFILES_ROOT/setup/artifacts.conf" ]] || return 1
    while IFS='|' read -r name version cpu url sha format root glibc size entries bytes extra; do
        [[ -n "$name" && "$name" != \#* ]] || continue
        [[ "$name" == "$module" && "$version" == "$ART_VERSION" && ( "$cpu" == "$arch" || "$cpu" == any ) ]] || continue
        dotfiles_artifact_url_valid "$url" || return 1
        [[ -z "$extra" &&
           "$sha" =~ ^[a-f0-9]{64}$ && ( "$format" == tar || "$format" == zip || "$format" == pdk || "$format" == git-tar || ( "$format" == raw && "$module" == websocat && "$root" == - ) ) &&
           "$root" =~ ^[[:alnum:]_.-]+$ && ( "$glibc" == - || "$glibc" =~ ^[0-9]+\.[0-9]+$ ) &&
           "$size" =~ ^[1-9][0-9]*$ ]] || return 1
        entries="${entries:-20000}"; bytes="${bytes:-4294967296}"
        [[ "$entries" =~ ^[1-9][0-9]{0,5}$ && "$bytes" =~ ^[1-9][0-9]{0,10}$ ]] &&
            (( entries <= 100000 && bytes <= 17179869184 )) || return 1
        ART_MAX_ENTRIES="$entries"; ART_MAX_BYTES="$bytes"
        ART_ARCH="$cpu"; ART_URL="$url"; ART_SHA="$sha"; ART_FORMAT="$format"; ART_STRIP="$root"; ART_GLIBC="$glibc"; ART_SIZE="$size"
        count=$((count + 1))
    done < "$DOTFILES_ROOT/setup/artifacts.conf"
    (( count == 1 )) || return 1
    if [[ "$ART_FORMAT" == pdk ]]; then
        dotfiles_pdk_lock "$module"
    elif [[ "$ART_FORMAT" == git-tar ]]; then
        [[ "$module" == orfs && "$ART_ARCH" == any && "$ART_STRIP" == orfs &&
           "$ART_URL" == "https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts.git" &&
           "$ORFS_COMMIT" =~ ^[a-f0-9]{40}$ && "$ORFS_TREE" =~ ^[a-f0-9]{40}$ ]]
    fi
}

# SHA agregado identifica la lista canonica de assets, no se presenta como
# hash upstream. Cada descarga tiene su SHA-256 oficial independiente.
dotfiles_pdk_lock() {
    local module="$1" family expected rows row name url sha size extra filename total=0
    local -A seen=()
    case "$module" in
        pdk-gf180) family=gf180mcu; expected="common.tar.zst gf180mcu_fd_io.tar.zst gf180mcu_fd_pr.tar.zst gf180mcu_fd_sc_mcu9t5v0.tar.zst" ;;
        pdk-sky130) family=sky130; expected="common.tar.zst sky130_fd_io.tar.zst sky130_fd_pr.tar.zst sky130_fd_sc_hd.tar.zst" ;;
        *) return 1 ;;
    esac
    [[ "$ART_ARCH" == any && "$ART_STRIP" == - ]] || return 1
    rows="$(grep "^$module|" "$DOTFILES_ROOT/setup/pdk-assets.conf")" || return 1
    sha="$(printf '%s\n' "$rows" | sha256sum)" || return 1
    [[ "${sha%% *}" == "$ART_SHA" ]] || return 1
    mapfile -t ART_PDK_ROWS <<< "$rows"
    (( ${#ART_PDK_ROWS[@]} == 4 )) || return 1
    for row in "${ART_PDK_ROWS[@]}"; do
        IFS='|' read -r name url sha size extra <<< "$row"
        filename="${url##*/}"
        [[ "$name" == "$module" && -z "$extra" &&
           "$url" == "https://github.com/fossi-foundation/ciel-releases/releases/download/$family-2fdf40d5736413bb321c31418462aefc17b919b8/$filename" &&
           " $expected " == *" $filename "* && ! ${seen[$filename]+yes} &&
           "$sha" =~ ^[a-f0-9]{64}$ && "$size" =~ ^[1-9][0-9]{0,9}$ ]] || return 1
        seen[$filename]=1
        total=$((total + size))
    done
    [[ "$total" == "$ART_SIZE" && "$ART_URL" == "https://github.com/fossi-foundation/ciel-releases/releases/download/$family-2fdf40d5736413bb321c31418462aefc17b919b8/common.tar.zst" ]]
}

dotfiles_pdk_extract() {
    local module="$1" stage="$2" payload="$3" row name url sha size extra target
    local -a archives=()
    mkdir -- "$stage/parts"
    for row in "${ART_PDK_ROWS[@]}"; do
        IFS='|' read -r name url sha size extra <<< "$row"
        target="$stage/parts/${url##*/}"
        download "$url" "$target" || return 1
        [[ "$(stat -c %s -- "$target")" == "$size" ]] &&
            printf '%s  %s\n' "$sha" "$target" | sha256sum --check --status || return 1
        archives+=("$target")
    done
    python3 "$DOTFILES_ROOT/lib/archive.py" extract-pdk "$payload" "$module" "$ART_MAX_ENTRIES" "$ART_MAX_BYTES" "${archives[@]}" || return 1
    rm -r -- "$stage/parts"
}

# Git verifica objetos de fuente, se comprueba commit/tree y luego el SHA
# y tamaño del tar determinista por el mismo contrato C4 que los binarios.
dotfiles_orfs_archive() {
    local stage="$1" archive="$2" source="$1/source.git"
    (
        export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0
        git init --quiet --bare --template= "$source" &&
        git -C "$source" -c core.hooksPath=/dev/null -c fetch.recurseSubmodules=false \
            fetch --no-tags --depth=1 "$ART_URL" "$ORFS_COMMIT" &&
        [[ "$(git -C "$source" rev-parse FETCH_HEAD)" == "$ORFS_COMMIT" &&
           "$(git -C "$source" rev-parse 'FETCH_HEAD^{tree}')" == "$ORFS_TREE" ]] &&
        git -C "$source" -c tar.umask=0022 archive --format=tar --prefix=orfs/ "$ORFS_COMMIT" > "$archive"
    ) || return 1
    rm -r -- "$source"
}

dotfiles_artifact_root() {
    local module="$1"
    ART_ROOT="$(dotfiles_checked_destination "$DOTFILES_ARTIFACT_ROOT/$module" 1)" || die "Raiz de artefacto incompatible."
    [[ ! -L "$ART_ROOT" && ( ! -e "$ART_ROOT" || -d "$ART_ROOT" ) ]] || die "Raiz de artefacto ajena: $ART_ROOT"
    dotfiles_path_owner "$ART_ROOT"
    dotfiles_path_writable_dir "$ART_ROOT"
    local destination
    for destination in "${DOTFILES_LINK_EFFECTIVE[@]}"; do
        [[ "$ART_ROOT" != "$destination" && "$ART_ROOT" != "$destination/"* && "$destination" != "$ART_ROOT/"* ]] ||
            die "Raiz de artefacto superpuesta: $ART_ROOT"
    done
    ART_ACTIVE="$ART_ROOT/active"
}

# strict=0: permite inspeccionar una instalacion externa existente, pero no
# atribuye propiedad. strict=1 antes de descargar o publicar un activador.
dotfiles_artifact_paths_preflight() {
    local module="$1" strict="${2:-0}" i dst fingerprint
    dotfiles_artifact_links_paths "$module"
    dotfiles_artifact_root "$module"
    for i in "${!DOTFILES_ARTIFACT_EFFECTIVE[@]}"; do
        dst="${DOTFILES_ARTIFACT_EFFECTIVE[i]}"
        if dotfiles_backup_find link "$dst"; then
            [[ "${DOTFILES_BACKUP[object]}" == "${DOTFILES_ARTIFACT_NAMES[i]}" && "$DOTFILES_BACKUP_STATUS" == applied ]] ||
                die "Activador con recuperacion pendiente o propiedad incompatible: $dst"
            if [[ -L "$dst" || -e "$dst" ]]; then
                fingerprint="$(dotfiles_object_fingerprint_for "$dst" "${DOTFILES_BACKUP[after]}")" || die "No se puede verificar $dst"
                [[ -L "$dst" && "$fingerprint" == "${DOTFILES_BACKUP[after]}" ]] ||
                    die "Activador modificado por el usuario: $dst (respaldo $DOTFILES_BACKUP_ID)"
            fi
        elif [[ -L "$dst" || -e "$dst" ]]; then
            [[ "$strict" == 0 ]] || die "Destino de artefacto ajeno o anterior a C4: $dst; no se sustituye. Conserva o migra manualmente el objeto."
            log "Artefacto: destino externo o anterior a C4: $dst; no se adopta."
        fi
        if [[ "$strict" == 1 ]]; then
            dotfiles_path_owner "$dst"
            dotfiles_path_writable_dir "$(dirname -- "$dst")"
        fi
    done
}

# Un recibo local identifica una descarga previamente verificada, no es una
# firma del proveedor ni acredita objetos ajenos al directorio de C4.
dotfiles_artifact_receipt() {
    local container="$1" verify="${2:-1}" extra fingerprint digest separators
    [[ "$container" == "$ART_ROOT/"* && "$(dirname -- "$container")" == "$ART_ROOT" &&
       -d "$container" && ! -L "$container" && -O "$container" &&
       "$(stat -c %a -- "$container")" == 700 && -d "$container/payload" &&
       ! -L "$container/payload" && -O "$container/payload" &&
       -f "$container/receipt" && ! -L "$container/receipt" && -O "$container/receipt" &&
       "$(stat -c %a -- "$container/receipt")" == 600 ]] || die "Payload o recibo ajeno/incompleto: $container"
    digest="$(sha256sum -- "$container/receipt")" || die "Recibo ilegible: $container"
    RECEIPT_META_SHA="${digest%% *}"
    if IFS= read -r -d '' _ < "$container/receipt"; then die "Recibo con byte NUL: $container"; fi
    local -a lines=()
    mapfile -t lines < "$container/receipt" || die "Recibo ilegible: $container"
    (( ${#lines[@]} == 1 )) && [[ ! "${lines[0]}" =~ [[:cntrl:]] ]] || die "Recibo invalido: $container"
    separators="${lines[0]//[^|]/}"
    [[ ${#separators} == 4 ]] || die "Recibo invalido: $container"
    IFS='|' read -r RECEIPT_VERSION RECEIPT_ARCH RECEIPT_SHA RECEIPT_URL RECEIPT_FINGERPRINT extra <<< "${lines[0]}"
    dotfiles_artifact_url_valid "$RECEIPT_URL" || die "Origen de recibo invalido."
    [[ -z "$extra" && "$RECEIPT_VERSION" =~ ^[0-9]+(\.[0-9]+)+(-b)?$ &&
       "$RECEIPT_ARCH" =~ ^(x86_64|aarch64|any)$ && "$RECEIPT_SHA" =~ ^[a-f0-9]{64}$ &&
       "$RECEIPT_FINGERPRINT" =~ ^(v2:)?[a-f0-9]{64}$ &&
       "$container" == "$ART_ROOT/$RECEIPT_VERSION-$RECEIPT_ARCH-$RECEIPT_SHA" ]] || die "Recibo invalido: $container"
    digest="$(sha256sum -- "$container/receipt")" || die "Recibo ilegible: $container"
    [[ "${digest%% *}" == "$RECEIPT_META_SHA" ]] || die "Recibo cambio durante lectura: $container"
    if [[ "$verify" == 1 ]]; then
        fingerprint="$(dotfiles_object_fingerprint_for "$container/payload" "$RECEIPT_FINGERPRINT")" || die "Payload ilegible: $container"
        [[ "$fingerprint" == "$RECEIPT_FINGERPRINT" ]] || die "Payload modificado: $container; se conserva."
    fi
}

dotfiles_artifact_active() {
    local module="$1" verify="${2:-1}" target
    ART_INSTALLED=""
    [[ -L "$ART_ACTIVE" || -e "$ART_ACTIVE" ]] || return 0
    dotfiles_backup_find link "$ART_ACTIVE" &&
        [[ "${DOTFILES_BACKUP[object]}" == "artifact-$module-active" ]] ||
        die "Referencia active sin propiedad C4: $ART_ACTIVE"
    [[ -L "$ART_ACTIVE" && "$DOTFILES_BACKUP_STATUS" == applied ]] || die "Referencia active incompatible: $ART_ACTIVE"
    target="$(readlink -- "$ART_ACTIVE")" || die "Referencia active ilegible."
    dotfiles_artifact_receipt "$target" "$verify"
    local arch
    arch="$(uname -m)"
    if [[ "$arch" == arm64 ]]; then arch=aarch64; fi
    if [[ "$RECEIPT_ARCH" != "$arch" ]]; then
        [[ "$RECEIPT_ARCH" == any ]] || die "Payload active de otra arquitectura."
        case "$module" in
            fonts|iosevka|iosevka-aile|iosevka-etoile|pdk-gf180|pdk-sky130|orfs) ;;
            *) die "Payload active de otra arquitectura." ;;
        esac
    fi
    ART_INSTALLED="$target"
}

dotfiles_artifact_status() {
    local module="$1" verify="${2:-0}" i suffix dst src
    dotfiles_artifact_paths_preflight "$module" 0
    dotfiles_artifact_active "$module" "$verify"
    if [[ "$verify" == 1 ]]; then
        dotfiles_artifact_contract "$module"
        if [[ -n "$ART_FONT_FAMILY" ]]; then
            dotfiles_font_matches "$ART_FONT_FAMILY" || die "Falta la familia $ART_FONT_FAMILY (Regular, Bold e Italic)."
        fi
        case "$module" in
            typst|tinymist|websocat)
                dotfiles_artifact_contract "$module"
                [[ -n "$ART_INSTALLED" && "$RECEIPT_VERSION" == "$ART_VERSION" ]] ||
                    die "Falta $module en la versión C4 fijada."
                ;;
        esac
    fi
    if [[ -n "$ART_INSTALLED" ]]; then
        dotfiles_artifact_contract "$module"
        if [[ "$verify" == 1 && "$RECEIPT_VERSION" == "$ART_VERSION" ]]; then
            dotfiles_artifact_catalog "$module" "$(uname -m)" || die "Sin entrada de integridad para $module."
            [[ "$RECEIPT_SHA" == "$ART_SHA" && "$RECEIPT_URL" == "$ART_URL" ]] || die "Recibo no coincide con el catalogo."
            dotfiles_artifact_abi "$module"
        fi
        log "$module: recibo C4 $RECEIPT_VERSION $RECEIPT_ARCH SHA-256 $RECEIPT_SHA (huella del payload $([[ "$verify" == 1 ]] && printf verificada || printf pendiente))."
        for i in "${!DOTFILES_ARTIFACT_EFFECTIVE[@]}"; do
            suffix="${DOTFILES_ARTIFACT_SUFFIXES[i]}"
            [[ -n "$suffix" ]] || continue
            dst="${DOTFILES_ARTIFACT_EFFECTIVE[i]}"
            if [[ "$suffix" == . ]]; then src="$ART_ACTIVE/payload"; else src="$ART_ACTIVE/payload/$suffix"; fi
            if [[ ! -L "$dst" || "$(readlink -- "$dst")" != "$src" ]]; then
                [[ "$verify" == 0 ]] || die "Falta activador C4 correcto: $dst"
                log "Activador pendiente: $dst"
            fi
        done
    else
        log "$module: sin recibo activo C4 (un ejecutable externo no certifica integridad)."
    fi
}

dotfiles_artifact_version() {
    local module="$1" binary="$2"
    case "$module" in
        nvim) "$binary" --version 2>/dev/null | sed -n '1s/^NVIM v//p' ;;
        typst|tinymist|websocat) "$binary" --version 2>/dev/null | awk 'NR==1 {sub(/^v/, "", $2); print $2}' ;;
        kitty|treesitter-cli) "$binary" --version 2>/dev/null | awk 'NR==1 {print $2}' ;;
        vscode) "$binary" --version 2>/dev/null | sed -n '1p' ;;
        zen) "$binary" --version 2>/dev/null | awk 'NR==1 {sub(/b$/, "-b", $NF); print $NF}' ;;
        serie) "$binary" --version 2>/dev/null | awk '$1=="serie" {print $2; exit}' ;;
        *) return 1 ;;
    esac
}

dotfiles_artifact_abi() {
    local glibc library caches
    if [[ "$ART_GLIBC" != - ]]; then
        glibc="$(dotfiles_platform_glibc || true)"
        [[ -n "$glibc" ]] && version_ge "$glibc" "$ART_GLIBC" ||
            die "ABI incompatible o desconocida: $ART_URL requiere glibc $ART_GLIBC."
    fi
    if [[ "$1" == klayout-python ]]; then
        python3 -I -c 'import sys; assert sys.implementation.name == "cpython" and sys.version_info[:2] == (3,12)' ||
            die "KLayout Python fijado requiere CPython 3.12; no se instala una ABI incompatible."
    fi
    # Fase B: una extension de Kitty x86_64 necesita GLIBCXX_3.4.29.
    # Consultar cache del cargador, nunca cambiar bibliotecas del sistema.
    if [[ "$1" == kitty && "$ART_ARCH" == x86_64 && "$ART_VERSION" == 0.49.1 ]]; then
        caches="$(LC_ALL=C ldconfig -p 2>/dev/null)" || die "No se pudo verificar libstdc++ para Kitty."
        library="$(awk '$1=="libstdc++.so.6" && /x86-64/ {print $NF; exit}' <<< "$caches")"
        [[ -f "$library" ]] && LC_ALL=C grep -aqF 'GLIBCXX_3.4.29' "$library" ||
            die "Kitty requiere GLIBCXX_3.4.29; revisa el proveedor nativo con Workstation."
    fi
}

dotfiles_artifact_payload_check() {
    local module="$1" payload="$2" expected="$3" arch="$4" observed
    if [[ "$module" == klayout-python ]]; then
        source "$DOTFILES_ROOT/lib/eda.sh"
        dotfiles_eda_klayout_check "$payload" "$expected" || die "Wheel KLayout incompatible."
        return 0
    fi
    if [[ "$module" == orfs ]]; then
        source "$DOTFILES_ROOT/lib/eda.sh"
        dotfiles_orfs_payload_check "$payload" || die "Fuente ORFS incompleta."
        return 0
    fi
    if [[ "$module" == pdk-gf180 || "$module" == pdk-sky130 ]]; then
        source "$DOTFILES_ROOT/lib/eda.sh"
        dotfiles_pdk_payload_check "$module" "$payload" || die "PDK incompleto o incompatible."
        return 0
    fi
    if [[ "$module" == oss-cad ]]; then
        python3 "$DOTFILES_ROOT/lib/archive.py" elf "$payload/$ART_EXEC" "$arch" || die "Arquitectura OSS CAD incompatible."
        source "$DOTFILES_ROOT/lib/eda.sh"
        dotfiles_eda_oss_check "$payload" "$expected" || die "Contenido OSS CAD incompatible."
        return 0
    fi
    if [[ -n "$ART_FONT_FAMILY" ]]; then
        [[ -f "$payload/$ART_EXEC" && ! -L "$payload/$ART_EXEC" ]] &&
            dotfiles_font_matches "$ART_FONT_FAMILY" "$payload/$ART_EXEC" ||
            die "El artefacto no contiene los estilos esperados de $ART_FONT_FAMILY."
        return 0
    fi
    if [[ "$module" == fonts ]]; then
        [[ -n "$(find "$payload" -type f \( -name '*.ttf' -o -name '*.otf' \) -print -quit)" ]] ||
            die "El artefacto no contiene fuentes."
        return 0
    fi
    [[ -f "$payload/$ART_EXEC" && ! -L "$payload/$ART_EXEC" && -x "$payload/$ART_EXEC" ]] ||
        die "El artefacto no contiene un ejecutable valido: $ART_EXEC"
    python3 "$DOTFILES_ROOT/lib/archive.py" elf "$payload/$ART_EXEC" "$arch" || die "Arquitectura incompatible."
    local probe="$payload/$ART_EXEC"
    if [[ "$module" == vscode ]]; then
        [[ -f "$payload/bin/code" && ! -L "$payload/bin/code" && -x "$payload/bin/code" &&
           -f "$payload/resources/app/resources/linux/code.png" &&
           -f "$payload/chrome-sandbox" && ! -L "$payload/chrome-sandbox" &&
           ! -u "$payload/chrome-sandbox" && ! -g "$payload/chrome-sandbox" ]] || die "Paquete VS Code incompatible."
        probe="$payload/bin/code"
    elif [[ "$module" == zen ]]; then
        [[ -f "$payload/browser/chrome/icons/default/default128.png" ]] || die "Paquete Zen incompleto."
    fi
    observed="$(dotfiles_artifact_version "$module" "$probe")" || die "No se pudo ejecutar $module."
    [[ "$observed" == "$expected" ]] && version_ge "$observed" "$ART_MIN" ||
        die "$module: version inesperada $observed (se esperaba $expected)."
    if [[ "$module" == kitty ]]; then
        [[ -x "$payload/bin/kitten" && ! -L "$payload/bin/kitten" && -f "$payload/share/icons/hicolor/256x256/apps/kitty.png" ]] ||
            die "Paquete Kitty incompleto."
        python3 "$DOTFILES_ROOT/lib/archive.py" elf "$payload/bin/kitten" "$arch" || die "Arquitectura kitten incompatible."
        observed="$("$payload/bin/kitten" --version | awk 'NR==1 {print $2}')" || die "No se pudo ejecutar kitten."
        [[ "$observed" == "$expected" ]] || die "Version kitten inesperada: $observed"
    fi
}

# No sustituye destinos ajenos. Alias estables primero, active al final:
# todas las actualizaciones de un grupo usan la misma referencia versionada.
dotfiles_artifact_activate() {
    local module="$1" container="$2" i dst src suffix
    dotfiles_artifact_paths_preflight "$module" 1
    for i in "${!DOTFILES_ARTIFACT_EFFECTIVE[@]}"; do
        dst="${DOTFILES_ARTIFACT_EFFECTIVE[i]}"
        suffix="${DOTFILES_ARTIFACT_SUFFIXES[i]}"
        if [[ -z "$suffix" ]]; then src="$container"
        elif [[ "$suffix" == . ]]; then src="$ART_ACTIVE/payload"
        else src="$ART_ACTIVE/payload/$suffix"; fi
        if [[ -L "$dst" && "$(readlink -- "$dst")" == "$src" ]]; then continue; fi
        # Revalidar inmediatamente antes de la publicacion de cada enlace.
        dotfiles_artifact_paths_preflight "$module" 1
        dotfiles_link_publish "${DOTFILES_ARTIFACT_NAMES[i]}" "$src" "$dst" artifact 1
    done
}

dotfiles_artifact_install() (
    local module="$1" current="" external="" arch container stage="" archive payload fingerprint policy=-
    dotfiles_artifact_contract "$module" || die "Artefacto desconocido."
    dotfiles_state_paths
    dotfiles_artifact_paths_preflight "$module" 0
    dotfiles_state_lock paths
    dotfiles_backups_require_ready
    export DOTFILES_OPERATION="${DOTFILES_OPERATION:-install}"
    if [[ -z "${DOTFILES_OPERATION_COMMIT:-}" && -e "$DOTFILES_ROOT/.git" ]]; then
        DOTFILES_OPERATION_COMMIT="$(dotfiles_git_read rev-parse --verify HEAD 2>/dev/null || true)"
        export DOTFILES_OPERATION_COMMIT
    fi
    dotfiles_artifact_paths_preflight "$module" 0
    dotfiles_artifact_active "$module"
    if [[ -n "$ART_INSTALLED" ]]; then
        current="$RECEIPT_VERSION"
        if [[ "$ART_MANAGED_ONLY" == 1 && "$current" == "$ART_VERSION" ]] ||
           { [[ "$ART_MANAGED_ONLY" == 0 ]] && binary_satisfies "$current" "$ART_MIN" "$ART_VERSION"; }; then
            if [[ "$current" == "$ART_VERSION" ]]; then
                dotfiles_artifact_catalog "$module" "$(uname -m)" || die "Sin entrada de integridad para $module $current."
                [[ "$RECEIPT_SHA" == "$ART_SHA" && "$RECEIPT_URL" == "$ART_URL" ]] || die "Recibo no coincide con el catalogo actual."
                dotfiles_artifact_abi "$module"
            fi
            dotfiles_artifact_payload_check "$module" "$ART_INSTALLED/payload" "$current" "$RECEIPT_ARCH"
            dotfiles_artifact_activate "$module" "$ART_INSTALLED"
            if [[ -n "$ART_FONT_FAMILY" ]] && ! dotfiles_font_matches "$ART_FONT_FAMILY"; then
                dotfiles_font_refresh "$ART_FONT_FAMILY"
            fi
            log "$module $current verificado localmente; se conserva el payload C4."
            exit 0
        fi
    elif [[ "$ART_MANAGED_ONLY" == 0 ]]; then
        if [[ "$module" == fonts ]]; then
            external="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/IosevkaNerdFont"
            if [[ -d "$external" && ! -L "$external" && -f "$external/.version" && ! -L "$external/.version" &&
                  -n "$(find "$external" -type f \( -name '*.ttf' -o -name '*.otf' \) -print -quit)" ]]; then
                current="$(cat "$external/.version")"
            fi
        elif [[ -n "$ART_FONT_FAMILY" ]]; then
            if dotfiles_font_matches "$ART_FONT_FAMILY"; then
                log "$ART_FONT_FAMILY externa disponible (Regular, Bold e Italic); se conserva sin adoptar sus archivos."
                exit 0
            fi
        else
            external="$(type -P "$ART_CMD" || true)"
            if [[ -n "$external" ]]; then current="$(dotfiles_artifact_version "$module" "$external" || true)"; fi
        fi
        if [[ -n "$current" ]] && binary_satisfies "$current" "$ART_MIN" "$ART_VERSION"; then
            log "$module $current externo/anterior a C4: compatible por version, integridad no certificada; se conserva."
            exit 0
        fi
    fi
    dotfiles_artifact_paths_preflight "$module" 1
    arch="$(uname -m)"
    dotfiles_artifact_catalog "$module" "$arch" || die "Sin artefacto con integridad fijada para $module $ART_VERSION $arch."
    dotfiles_artifact_abi "$module"
    container="$ART_ROOT/$ART_VERSION-$ART_ARCH-$ART_SHA"
    if [[ -e "$container" || -L "$container" ]]; then
        dotfiles_artifact_receipt "$container"
        [[ "$RECEIPT_URL" == "$ART_URL" ]] || die "Origen del recibo distinto del catalogo."
        dotfiles_artifact_payload_check "$module" "$container/payload" "$ART_VERSION" "$ART_ARCH"
    else
        require_command python3
        mkdir -p -- "$ART_ROOT"
        stage="$(umask 077; mktemp -d -- "$ART_ROOT/.stage.XXXXXX")" || die "No se pudo preparar el artefacto."
        trap 'if [[ -n "$stage" ]]; then rm -rf -- "$stage"; fi' EXIT
        archive="$stage/download"
        payload="$stage/payload"
        mkdir -- "$payload"
        log "Descargando $module $ART_VERSION ($ART_ARCH)..."
        if [[ "$ART_FORMAT" == pdk ]]; then
            dotfiles_pdk_extract "$module" "$stage" "$payload" || die "Assets PDK incompatibles; referencia anterior intacta."
        else
            local archive_format="$ART_FORMAT"
            if [[ "$ART_FORMAT" == git-tar ]]; then
                dotfiles_orfs_archive "$stage" "$archive" || die "Fuente ORFS no verificable."
                archive_format=tar
            else
                download "$ART_URL" "$archive" || die "Descarga incompleta; referencia anterior intacta."
            fi
            [[ "$(stat -c %s -- "$archive")" == "$ART_SIZE" ]] &&
                printf '%s  %s\n' "$ART_SHA" "$archive" | sha256sum --check --status ||
                die "Tamaño o SHA-256 incorrecto: $module; referencia anterior intacta."
            if [[ "$module" == vscode ]]; then policy=vscode; fi
            if [[ "$archive_format" == raw ]]; then
                install -m 0755 -- "$archive" "$payload/$ART_EXEC" || die "No se pudo preparar $module."
            else
                python3 "$DOTFILES_ROOT/lib/archive.py" extract "$archive" "$payload" "$archive_format" "$ART_STRIP" "$ART_MAX_ENTRIES" "$ART_MAX_BYTES" "$policy" ||
                    die "Archivo de $module incompatible; referencia anterior intacta."
            fi
        fi
        dotfiles_artifact_payload_check "$module" "$payload" "$ART_VERSION" "$ART_ARCH"
        if [[ "$module" == kitty ]]; then
            [[ ! -e "$payload/guts-kitty.desktop" && ! -L "$payload/guts-kitty.desktop" ]] || die "Lanzador inesperado en paquete."
            python3 "$DOTFILES_ROOT/lib/archive.py" desktop "$payload/guts-kitty.desktop" \
                "$ART_ACTIVE/payload/bin/kitty" "$ART_ACTIVE/payload/share/icons/hicolor/256x256/apps/kitty.png"
        elif [[ "$module" == vscode || "$module" == zen ]]; then
            [[ ! -e "$payload/guts-$module.desktop" && ! -L "$payload/guts-$module.desktop" ]] || die "Lanzador inesperado."
            if [[ "$module" == vscode ]]; then
                python3 "$DOTFILES_ROOT/lib/archive.py" desktop "$payload/guts-vscode.desktop" \
                    "$ART_ACTIVE/payload/bin/code" "$ART_ACTIVE/payload/resources/app/resources/linux/code.png" vscode
            else
                python3 "$DOTFILES_ROOT/lib/archive.py" desktop "$payload/guts-zen.desktop" \
                    "$ART_ACTIVE/payload/zen" "$ART_ACTIVE/payload/browser/chrome/icons/default/default128.png" zen
                # Las actualizaciones del navegador no deben mutar un payload C4.
                [[ ! -e "$payload/distribution" && ! -L "$payload/distribution" ]] || die "Politica Zen preexistente."
                mkdir -- "$payload/distribution"
                printf '%s\n' '{"policies":{"DisableAppUpdate":true}}' > "$payload/distribution/policies.json"
            fi
        elif [[ "$module" == fonts ]]; then
            [[ ! -e "$payload/.version" && ! -L "$payload/.version" ]] || die "Marcador inesperado en paquete."
            printf 'v%s\n' "$ART_VERSION" > "$payload/.version"
        fi
        if [[ "$ART_FORMAT" != pdk ]]; then rm -- "$archive"; fi
        fingerprint="$(dotfiles_object_fingerprint "$payload")" || die "No se pudo verificar el payload."
        (umask 077; printf '%s|%s|%s|%s|%s\n' "$ART_VERSION" "$ART_ARCH" "$ART_SHA" "$ART_URL" "$fingerprint" > "$stage/receipt")
        [[ ! -e "$container" && ! -L "$container" ]] || die "Aparecio un payload concurrente."
        mv -nT -- "$stage" "$container" || die "No se pudo conservar el payload."
        [[ ! -e "$stage" ]] || die "No se publico el payload."
        stage=""
        dotfiles_artifact_receipt "$container"
    fi
    if [[ "$module" == fonts || -n "$ART_FONT_FAMILY" ]]; then
        require_command fc-cache
        fc-cache -f "$container/payload" || die "No se pudo preparar la cache; referencia anterior intacta."
    fi
    dotfiles_artifact_activate "$module" "$container"
    if [[ -n "$ART_FONT_FAMILY" ]]; then
        dotfiles_font_refresh "$ART_FONT_FAMILY"
    fi
    log "$module $ART_VERSION instalado (SHA-256 $ART_SHA)."
)
