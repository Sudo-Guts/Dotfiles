#!/usr/bin/env bash

# Los arrays mantienen la interfaz de C3/C4. Cada fila declara un destino.
# shellcheck disable=SC2034
DOTFILES_LINK_NAMES=() DOTFILES_LINK_SOURCES=() DOTFILES_LINK_DESTINATIONS=()
DOTFILES_ARTIFACT_MODULES=() DOTFILES_ARTIFACT_NAMES=() DOTFILES_ARTIFACT_DESTINATIONS=() DOTFILES_ARTIFACT_SUFFIXES=()
DOTFILES_ARTIFACT_ROOT="$HOME/.local/opt/dotfiles-artifacts"

dotfiles_manifest_link() {
    DOTFILES_LINK_NAMES+=("$1")
    DOTFILES_LINK_SOURCES+=("$2")
    DOTFILES_LINK_DESTINATIONS+=("$3")
}

dotfiles_manifest_artifact() {
    DOTFILES_ARTIFACT_MODULES+=("$1")
    DOTFILES_ARTIFACT_NAMES+=("$2")
    DOTFILES_ARTIFACT_DESTINATIONS+=("$3")
    DOTFILES_ARTIFACT_SUFFIXES+=("$4")
}

dotfiles_manifest_link zshrc "$DOTFILES_ROOT/config/zsh/.zshrc" "$HOME/.zshrc"
dotfiles_manifest_link nvim "$DOTFILES_ROOT/config/nvim" "${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
dotfiles_manifest_link kitty "$DOTFILES_ROOT/config/kitty" "${XDG_CONFIG_HOME:-$HOME/.config}/kitty"
dotfiles_manifest_link dotfiles "$DOTFILES_ROOT/bin/dotfiles" "$HOME/.local/bin/dotfiles"
dotfiles_manifest_link ruff "$DOTFILES_ROOT/config/ruff/ruff.toml" "${XDG_CONFIG_HOME:-$HOME/.config}/ruff/ruff.toml"
dotfiles_manifest_link btop-theme "$DOTFILES_ROOT/config/btop/mocha.theme" "${XDG_CONFIG_HOME:-$HOME/.config}/btop/themes/mocha.theme"
dotfiles_manifest_link vscode-settings "$DOTFILES_ROOT/config/vscode/settings.json" "${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json"
dotfiles_manifest_link vscode-keybindings "$DOTFILES_ROOT/config/vscode/keybindings.json" "${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/keybindings.json"

# Los módulos C4 publican active al final de su grupo.
dotfiles_manifest_artifact nvim artifact-nvim-bin "$HOME/.local/bin/nvim" bin/nvim
dotfiles_manifest_artifact nvim artifact-nvim-active "$DOTFILES_ARTIFACT_ROOT/nvim/active" ''
dotfiles_manifest_artifact kitty artifact-kitty-bin "$HOME/.local/bin/kitty" bin/kitty
dotfiles_manifest_artifact kitty artifact-kitten-bin "$HOME/.local/bin/kitten" bin/kitten
dotfiles_manifest_artifact kitty artifact-kitty-desktop "${XDG_DATA_HOME:-$HOME/.local/share}/applications/kitty.desktop" guts-kitty.desktop
dotfiles_manifest_artifact kitty artifact-kitty-active "$DOTFILES_ARTIFACT_ROOT/kitty/active" ''
dotfiles_manifest_artifact serie artifact-serie-bin "$HOME/.local/bin/serie" serie
dotfiles_manifest_artifact serie artifact-serie-active "$DOTFILES_ARTIFACT_ROOT/serie/active" ''
dotfiles_manifest_artifact treesitter-cli artifact-treesitter-cli-bin "$HOME/.local/bin/tree-sitter" tree-sitter
dotfiles_manifest_artifact treesitter-cli artifact-treesitter-cli-active "$DOTFILES_ARTIFACT_ROOT/treesitter-cli/active" ''
dotfiles_manifest_artifact fonts artifact-fonts-dir "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/IosevkaNerdFont" .
dotfiles_manifest_artifact fonts artifact-fonts-active "$DOTFILES_ARTIFACT_ROOT/fonts/active" ''
dotfiles_manifest_artifact iosevka artifact-iosevka-dir "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/Iosevka" .
dotfiles_manifest_artifact iosevka artifact-iosevka-active "$DOTFILES_ARTIFACT_ROOT/iosevka/active" ''
dotfiles_manifest_artifact iosevka-aile artifact-iosevka-aile-dir "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/IosevkaAile" .
dotfiles_manifest_artifact iosevka-aile artifact-iosevka-aile-active "$DOTFILES_ARTIFACT_ROOT/iosevka-aile/active" ''
dotfiles_manifest_artifact iosevka-etoile artifact-iosevka-etoile-dir "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/IosevkaEtoile" .
dotfiles_manifest_artifact iosevka-etoile artifact-iosevka-etoile-active "$DOTFILES_ARTIFACT_ROOT/iosevka-etoile/active" ''
dotfiles_manifest_artifact vscode artifact-vscode-bin "$HOME/.local/bin/code" bin/code
dotfiles_manifest_artifact vscode artifact-vscode-desktop "${XDG_DATA_HOME:-$HOME/.local/share}/applications/guts-vscode.desktop" guts-vscode.desktop
dotfiles_manifest_artifact vscode artifact-vscode-active "$DOTFILES_ARTIFACT_ROOT/vscode/active" ''
dotfiles_manifest_artifact zen artifact-zen-bin "$HOME/.local/bin/zen" zen
dotfiles_manifest_artifact zen artifact-zen-desktop "${XDG_DATA_HOME:-$HOME/.local/share}/applications/guts-zen.desktop" guts-zen.desktop
dotfiles_manifest_artifact zen artifact-zen-active "$DOTFILES_ARTIFACT_ROOT/zen/active" ''
dotfiles_manifest_artifact typst artifact-typst-bin "$HOME/.local/bin/typst" typst
dotfiles_manifest_artifact typst artifact-typst-active "$DOTFILES_ARTIFACT_ROOT/typst/active" ''
dotfiles_manifest_artifact tinymist artifact-tinymist-bin "$HOME/.local/bin/tinymist" tinymist
dotfiles_manifest_artifact tinymist artifact-tinymist-active "$DOTFILES_ARTIFACT_ROOT/tinymist/active" ''
dotfiles_manifest_artifact websocat artifact-websocat-bin "$HOME/.local/bin/websocat" websocat
dotfiles_manifest_artifact websocat artifact-websocat-active "$DOTFILES_ARTIFACT_ROOT/websocat/active" ''
dotfiles_manifest_artifact oss-cad artifact-oss-cad-active "$DOTFILES_ARTIFACT_ROOT/oss-cad/active" ''
dotfiles_manifest_artifact pdk-gf180 artifact-pdk-gf180-active "$DOTFILES_ARTIFACT_ROOT/pdk-gf180/active" ''
dotfiles_manifest_artifact pdk-sky130 artifact-pdk-sky130-active "$DOTFILES_ARTIFACT_ROOT/pdk-sky130/active" ''
dotfiles_manifest_artifact orfs artifact-orfs-active "$DOTFILES_ARTIFACT_ROOT/orfs/active" ''
dotfiles_manifest_artifact klayout-python artifact-klayout-python-active "$DOTFILES_ARTIFACT_ROOT/klayout-python/active" ''

unset -f dotfiles_manifest_link dotfiles_manifest_artifact
