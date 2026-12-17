# Interfaz de proyecto GUTS ASIC. No instala herramientas.
.DEFAULT_GOAL := help
include technology.mk
TOP ?= counter
TB_TOP ?= tb
RTL_FILES ?= rtl_files.txt
SIM_TB ?= ../SIM/tb.v
FPV_CONFIG ?= formal/fpv/counter.sby
DOTFILES ?= dotfiles
RUN ?=
VIEW ?=
export TOP TB_TOP RTL_FILES SIM_TB FPV_CONFIG DOTFILES TECHNOLOGY PDK_VARIANT CELL_LIBRARY CORNER RUN VIEW

.PHONY: help check lint sim fpv synth lec gls floorplan place placement cts route routing sta drc lvs gds gdsii gui all clean
help:
	@python3 -B run.py help

check lint sim fpv synth lec gls floorplan place placement cts route routing sta drc lvs gds gdsii gui all clean:
	@python3 -B run.py $@
