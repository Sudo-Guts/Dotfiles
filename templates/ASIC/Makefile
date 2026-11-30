# Interfaz de proyecto GUTS ASIC. No instala herramientas.
.DEFAULT_GOAL := help
include technology.mk
TOP ?= counter
TB_TOP ?= tb
RTL_FILES ?= rtl_files.txt
SIM_TB ?= ../SIM/tb.v
FPV_CONFIG ?= formal/fpv/counter.sby
DOTFILES ?= dotfiles
export TOP TB_TOP RTL_FILES SIM_TB FPV_CONFIG DOTFILES TECHNOLOGY PDK_VARIANT CELL_LIBRARY CORNER

.PHONY: help lint sim fpv synth lec gls floorplan placement cts routing sta drc lvs gdsii
help:
	@python3 -B run.py help

lint sim fpv synth lec gls floorplan placement cts routing sta drc lvs gdsii:
	@python3 -B run.py $@
