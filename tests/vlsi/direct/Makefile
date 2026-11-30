# Laboratorio experimental, no es el Makefile productivo ASIC.
.DEFAULT_GOAL := help
.NOTPARALLEL:
DOTFILES ?= dotfiles
TECHNOLOGY ?= gf180
RUN ?=
OPENROAD_EXE ?=
OPENROAD_SHA256 ?=
KLAYOUT_EXE ?=
KLAYOUT_SHA256 ?=
PYTHON_EXE ?=
PYTHON_SHA256 ?=
STREAM_SCRIPT ?=
export DOTFILES TECHNOLOGY RUN OPENROAD_EXE OPENROAD_SHA256 KLAYOUT_EXE KLAYOUT_SHA256
export PYTHON_EXE PYTHON_SHA256 STREAM_SCRIPT
.PHONY: help audit floorplan placement cts routing sta gds drc lvs all
help:
	@printf '%s\n' 'Laboratorio DIRECT (no aprobado): audit TECHNOLOGY=gf180|sky130' \
	  'Etapas candidatas: floorplan placement cts routing sta gds drc lvs all' \
	  'Requiere proveedor verificado y RUN preparado externamente. No instala ni modifica Core.'
audit:
	@bash ./run-stage.sh audit
floorplan placement cts routing sta gds drc lvs:
	@bash ./run-stage.sh $@
all:
	@set -e; for step in floorplan placement cts routing sta gds drc lvs; do \
	    bash ./run-stage.sh "$$step"; \
	done
