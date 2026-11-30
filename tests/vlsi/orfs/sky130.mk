# Candidato ORFS: todos los LEF/LIB/GDS/CDL/decks de su plataforma vendorizada.
export DESIGN_NAME = counter
export PLATFORM = sky130hd
export VERILOG_FILES = $(GUTS_COUNTER_DIR)/counter.v
export SDC_FILE = $(GUTS_COUNTER_DIR)/orfs/counter.sdc
export DIE_AREA = 0 0 100 100
export CORE_AREA = 5 5 95 95
export PLACE_DENSITY = 0.40
