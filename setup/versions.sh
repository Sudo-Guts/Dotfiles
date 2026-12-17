#!/usr/bin/env bash

# ============================================================
# Managed Versions
# ============================================================
#
# GUTS Dotfiles
#
# Versiones utilizadas por los instaladores de setup/modules/.
#
# Los plugins de Neovim se fijan por separado mediante:
#
#   config/nvim/lazy-lock.json
#
# Las herramientas administradas por Mason se definen en:
#
#   config/nvim/lua/config/nvim/tools.lua
#
# ============================================================

# shellcheck disable=SC2034


# ============================================================
# Neovim
# ============================================================

NVIM_VERSION="${NVIM_VERSION:-v0.12.5}"
NVIM_MIN_VERSION="0.12.0"


# ============================================================
# Kitty
# ============================================================

KITTY_VERSION="${KITTY_VERSION:-0.49.1}"
KITTY_MIN_VERSION="0.49.1"


# ============================================================
# Serie
# ============================================================

SERIE_VERSION="${SERIE_VERSION:-v0.10.1}"
SERIE_MIN_VERSION="0.10.1"

# Las sumas por version y arquitectura se fijan en setup/artifacts.conf.


# ============================================================
# Tree-sitter CLI
# ============================================================

TREE_SITTER_VERSION="${TREE_SITTER_VERSION:-v0.27.0}"
TREE_SITTER_MIN_VERSION="0.26.1"


# ============================================================
# Nerd Fonts
# ============================================================

NERD_FONT_VERSION="${NERD_FONT_VERSION:-v3.4.0}"

# D2: artefactos del entorno de desarrollo, versiones iniciales.
VSCODE_VERSION="1.148.0"
ZEN_VERSION="1.24.3-b" # etiqueta upstream 1.24.3b
FASTFETCH_VERSION="2.72.0"

# N4: Typst, Tinymist con Typstyle integrado y transporte de la vista previa.
TYPST_VERSION="0.15.1"
TINYMIST_VERSION="0.15.14"
WEBSOCAT_VERSION="1.14.2"

# V1-V3: un unico bundle para herramientas EDA aisladas.
OSS_CAD_VERSION="2026.11.29"

# V4: release Ciel de open-pdks 2fdf40d5736413bb321c31418462aefc17b919b8.
PDK_VERSION="2026.11.20"

# V5: fuente ORFS, sin ejecutar scripts de instalacion upstream.
ORFS_VERSION="2026.11.29"
ORFS_COMMIT="8ba54e723175036fbe1a3541c7a1141cfc4f83b9"
ORFS_TREE="66e66aa43361689b1709926e837cf2b8d2623e71"
OPENROAD_COMMIT="93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b"

# V6: wheel exacto de KLayout Python utilizado por el lock ORFS, CPython 3.12.
KLAYOUT_PY_VERSION="0.30.13"
