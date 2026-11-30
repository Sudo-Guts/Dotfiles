# Candidato ORFS: vistas vendorizadas, NO PDK Ciel. Sin decks públicos GF180.
export DESIGN_NAME = counter
export PLATFORM = gf180
export TRACK_OPTION = 9t
export METAL_OPTION = 5LM_1TM
export KVALUE = 9
export POWER_OPTION = 5v0
export CORNER = TC
export VERILOG_FILES = $(GUTS_COUNTER_DIR)/counter.v
export SDC_FILE = $(GUTS_COUNTER_DIR)/orfs/counter.sdc
export DIE_AREA = 0 0 200 200
export CORE_AREA = 10 10 190 190
export PLACE_DENSITY = 0.50
