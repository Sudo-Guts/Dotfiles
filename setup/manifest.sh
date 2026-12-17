#!/usr/bin/env bash

# Una sola declaración para instalar y comprobar los enlaces.
# shellcheck disable=SC2034

DOTFILES_LINK_NAMES=(zshrc nvim kitty dotfiles ruff tmux btop-theme fastfetch vscode-settings)

DOTFILES_LINK_SOURCES=(
    "$DOTFILES_ROOT/config/zsh/.zshrc"
    "$DOTFILES_ROOT/config/nvim"
    "$DOTFILES_ROOT/config/kitty"
    "$DOTFILES_ROOT/bin/dotfiles"
    "$DOTFILES_ROOT/config/ruff/ruff.toml"
    "$DOTFILES_ROOT/config/tmux/tmux.conf"
    "$DOTFILES_ROOT/config/btop/mocha.theme"
    "$DOTFILES_ROOT/config/fastfetch/config.jsonc"
    "$DOTFILES_ROOT/config/vscode/settings.json"
)

DOTFILES_LINK_DESTINATIONS=(
    "$HOME/.zshrc"
    "${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
    "${XDG_CONFIG_HOME:-$HOME/.config}/kitty"
    "$HOME/.local/bin/dotfiles"
    "${XDG_CONFIG_HOME:-$HOME/.config}/ruff/ruff.toml"
    "${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf"
    "${XDG_CONFIG_HOME:-$HOME/.config}/btop/themes/mocha.theme"
    "${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/config.jsonc"
    "${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json"
)

# C4: activadores de artefactos; NO se aplican con dotfiles link.
# Cada grupo conmuta una unica referencia active al final de la instalacion.
DOTFILES_ARTIFACT_ROOT="$HOME/.local/opt/dotfiles-artifacts"
DOTFILES_ARTIFACT_MODULES=(nvim nvim kitty kitty kitty kitty serie serie treesitter-cli treesitter-cli fonts fonts fastfetch fastfetch vscode vscode vscode zen zen zen typst typst tinymist tinymist websocat websocat oss-cad pdk-gf180 pdk-sky130 orfs klayout-python)
DOTFILES_ARTIFACT_NAMES=(artifact-nvim-bin artifact-nvim-active artifact-kitty-bin artifact-kitten-bin artifact-kitty-desktop artifact-kitty-active artifact-serie-bin artifact-serie-active artifact-treesitter-cli-bin artifact-treesitter-cli-active artifact-fonts-dir artifact-fonts-active artifact-fastfetch-bin artifact-fastfetch-active artifact-vscode-bin artifact-vscode-desktop artifact-vscode-active artifact-zen-bin artifact-zen-desktop artifact-zen-active artifact-typst-bin artifact-typst-active artifact-tinymist-bin artifact-tinymist-active artifact-websocat-bin artifact-websocat-active artifact-oss-cad-active artifact-pdk-gf180-active artifact-pdk-sky130-active artifact-orfs-active artifact-klayout-python-active)
DOTFILES_ARTIFACT_DESTINATIONS=(
    "$HOME/.local/bin/nvim" "$DOTFILES_ARTIFACT_ROOT/nvim/active"
    "$HOME/.local/bin/kitty" "$HOME/.local/bin/kitten" "${XDG_DATA_HOME:-$HOME/.local/share}/applications/kitty.desktop" "$DOTFILES_ARTIFACT_ROOT/kitty/active"
    "$HOME/.local/bin/serie" "$DOTFILES_ARTIFACT_ROOT/serie/active"
    "$HOME/.local/bin/tree-sitter" "$DOTFILES_ARTIFACT_ROOT/treesitter-cli/active"
    "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/IosevkaNerdFont" "$DOTFILES_ARTIFACT_ROOT/fonts/active"
    "$HOME/.local/bin/fastfetch" "$DOTFILES_ARTIFACT_ROOT/fastfetch/active"
    "$HOME/.local/bin/code" "${XDG_DATA_HOME:-$HOME/.local/share}/applications/guts-vscode.desktop" "$DOTFILES_ARTIFACT_ROOT/vscode/active"
    "$HOME/.local/bin/zen" "${XDG_DATA_HOME:-$HOME/.local/share}/applications/guts-zen.desktop" "$DOTFILES_ARTIFACT_ROOT/zen/active"
    "$HOME/.local/bin/typst" "$DOTFILES_ARTIFACT_ROOT/typst/active"
    "$HOME/.local/bin/tinymist" "$DOTFILES_ARTIFACT_ROOT/tinymist/active"
    "$HOME/.local/bin/websocat" "$DOTFILES_ARTIFACT_ROOT/websocat/active"
    "$DOTFILES_ARTIFACT_ROOT/oss-cad/active"
    "$DOTFILES_ARTIFACT_ROOT/pdk-gf180/active" "$DOTFILES_ARTIFACT_ROOT/pdk-sky130/active" "$DOTFILES_ARTIFACT_ROOT/orfs/active"
    "$DOTFILES_ARTIFACT_ROOT/klayout-python/active"
)
DOTFILES_ARTIFACT_SUFFIXES=(bin/nvim '' bin/kitty bin/kitten guts-kitty.desktop '' serie '' tree-sitter '' . '' usr/bin/fastfetch '' bin/code guts-vscode.desktop '' zen guts-zen.desktop '' typst '' tinymist '' websocat '' '' '' '' '' '')
