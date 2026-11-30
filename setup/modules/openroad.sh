#!/usr/bin/env bash
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
dotfiles_vlsi_gate openroad
die "OpenROAD pendiente: $DOTFILES_VLSI_GATE_REASON"
