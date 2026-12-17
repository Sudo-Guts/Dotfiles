# Selección explícita de tecnología, sin variables globales PDK.
# Candidatas Ciel verificadas para síntesis/GLS; NO certificadas para ORFS.
TECHNOLOGY ?= gf180
ifeq ($(TECHNOLOGY),gf180)
PDK_VARIANT ?= gf180mcuC
CELL_LIBRARY ?= gf180mcu_fd_sc_mcu9t5v0
CORNER ?= tt_025C_5v00
else ifeq ($(TECHNOLOGY),sky130)
PDK_VARIANT ?= sky130A
CELL_LIBRARY ?= sky130_fd_sc_hd
CORNER ?= tt_025C_1v80
else
$(error Tecnología no aprobada: $(TECHNOLOGY))
endif
