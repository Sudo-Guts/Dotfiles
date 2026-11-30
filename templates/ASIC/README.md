# Plantilla ASIC — GUTS Digital VLSI

Copia esta carpeta **solamente si ASIC/ no existe** en tu proyecto.
Conserva tus directorios RTL/, SIM/, C0DE/ e ISE/; no se modifican.
El contador de tests/vlsi es la primera referencia de validación.
Configura rtl_files.txt, TOP, TB_TOP, SIM_TB y FPV_CONFIG.

```bash
make -C ASIC lint sim fpv synth lec gls TECHNOLOGY=gf180
make -C ASIC synth gls TECHNOLOGY=sky130
```

Los objetivos usan `dotfiles eda` (o DOTFILES=/ruta/al/bin/dotfiles)
y la tecnología declarada en technology.mk. El proveedor y los PDK
deben estar preparados. No se instala nada desde Make, no hay PATH,
PDK_ROOT ni bibliotecas globales. Los archivos RTL/SIM son relativos
al proyecto. Verilog/SystemVerilog compatible con el frontend nativo
de Yosys es el alcance inicial; Slang y GHDL están disponibles en
la CLI EDA para integraciones explícitas, no se mezclan frontends.

Cada objetivo tiene una salida **nueva** en build/<tecnología>/.
No sobrescribe ni limpia una ejecución previa. Synthesis produce
generic.v y mapped.v; lec demuestra la equivalencia de RTL con la
netlist genérica; gls simula la netlist mapeada con modelos propios
de la biblioteca, sin SDF. Los objetivos lec y gls se preparan de
forma independiente, incluso si no se ejecutó synth antes.

FPV usa el archivo SBY del proyecto. El ejemplo comprueba reset,
habilitación y retención del contador. Adaptar propiedades y lista
de archivos a tu diseño antes de utilizarlo.

Los objetivos floorplan, placement, cts, routing, sta, drc, lvs,
gdsii **fallan explícitamente sin generar resultados**: todavía no
hay combinación OpenROAD/ORFS/PDK/signoff aprobada. Los tests físicos
acotados de SKY130 no sustituyen un flujo completo. Consulta setup/VLSI.md.
