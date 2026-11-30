#!/usr/bin/env bash
source "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
dotfiles_vlsi_gate vlsi-signoff
die "Signoff pendiente: $DOTFILES_VLSI_GATE_REASON"
