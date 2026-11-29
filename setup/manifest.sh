#!/usr/bin/env bash

# Una sola declaración para instalar y comprobar los enlaces.
# shellcheck disable=SC2034

DOTFILES_LINK_NAMES=(zshrc nvim kitty dotfiles ruff)

DOTFILES_LINK_SOURCES=(
    "$DOTFILES_ROOT/config/zsh/.zshrc"
    "$DOTFILES_ROOT/config/nvim"
    "$DOTFILES_ROOT/config/kitty"
    "$DOTFILES_ROOT/bin/dotfiles"
    "$DOTFILES_ROOT/config/ruff/ruff.toml"
)

DOTFILES_LINK_DESTINATIONS=(
    "$HOME/.zshrc"
    "${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
    "${XDG_CONFIG_HOME:-$HOME/.config}/kitty"
    "$HOME/.local/bin/dotfiles"
    "${XDG_CONFIG_HOME:-$HOME/.config}/ruff/ruff.toml"
)

# C4: activadores de artefactos; NO se aplican con dotfiles link.
# Cada grupo conmuta una unica referencia active al final de la instalacion.
DOTFILES_ARTIFACT_ROOT="$HOME/.local/opt/dotfiles-artifacts"
DOTFILES_ARTIFACT_MODULES=(nvim nvim kitty kitty kitty kitty serie serie treesitter-cli treesitter-cli fonts fonts)
DOTFILES_ARTIFACT_NAMES=(artifact-nvim-bin artifact-nvim-active artifact-kitty-bin artifact-kitten-bin artifact-kitty-desktop artifact-kitty-active artifact-serie-bin artifact-serie-active artifact-treesitter-cli-bin artifact-treesitter-cli-active artifact-fonts-dir artifact-fonts-active)
DOTFILES_ARTIFACT_DESTINATIONS=(
    "$HOME/.local/bin/nvim" "$DOTFILES_ARTIFACT_ROOT/nvim/active"
    "$HOME/.local/bin/kitty" "$HOME/.local/bin/kitten" "${XDG_DATA_HOME:-$HOME/.local/share}/applications/kitty.desktop" "$DOTFILES_ARTIFACT_ROOT/kitty/active"
    "$HOME/.local/bin/serie" "$DOTFILES_ARTIFACT_ROOT/serie/active"
    "$HOME/.local/bin/tree-sitter" "$DOTFILES_ARTIFACT_ROOT/treesitter-cli/active"
    "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/IosevkaNerdFont" "$DOTFILES_ARTIFACT_ROOT/fonts/active"
)
DOTFILES_ARTIFACT_SUFFIXES=(bin/nvim '' bin/kitty bin/kitten guts-kitty.desktop '' serie '' tree-sitter '' . '')
