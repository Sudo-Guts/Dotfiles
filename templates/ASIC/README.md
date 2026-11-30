# Plantilla ASIC — GUTS Digital VLSI

Copia esta carpeta **solamente si ASIC/ no existe** en tu proyecto.
Conserva tus directorios RTL/, SIM/, C0DE/ e ISE/; no se modifican.
El contador de tests/vlsi es la primera referencia de validación.
Configura rtl_files.txt, TOP, TB_TOP, SIM_TB y FPV_CONFIG.

```bash
make -C ASIC check TECHNOLOGY=gf180
make -C ASIC check TECHNOLOGY=sky130
```

Los objetivos usan `dotfiles eda` (o DOTFILES=/ruta/al/bin/dotfiles)
y la tecnología declarada en technology.mk. El proveedor y los PDK
deben estar preparados. No se instala nada desde Make, no hay PATH,
PDK_ROOT ni bibliotecas globales. Los archivos RTL/SIM son relativos
al proyecto. Verilog/SystemVerilog compatible con el frontend nativo
de Yosys es el alcance inicial; Slang y GHDL están disponibles en
la CLI EDA para integraciones explícitas, no se mezclan frontends.

Cada objetivo tiene una salida **nueva** en build/<tecnología>/.
No sobrescribe una ejecución previa. `synth` produce generic.v y
mapped.v; `lec` demuestra equivalencia RTL con ambas netlists mediante
EQY. Para la mapeada importa funciones/secuenciales de la Liberty exacta
y rechaza celdas sin modelo (no permite blackboxes); `gls` usa modelos
Verilog de la misma biblioteca, sin SDF. Los objetivos lec y gls se
preparan independientemente. `check` ejecuta lint, sim, fpv, síntesis,
ambas LEC y GLS, reutilizando la misma síntesis para LEC y GLS. Es un
control lógico, no signoff.

`make gui RUN=sim-xxxxxxxx VIEW=counter.vcd TECHNOLOGY=gf180`
abre el resultado seleccionado en GTKWave (VCD/FST) o KLayout
(GDS/OAS); requiere el visor nativo y sesión gráfica si corresponde.
No selecciona automáticamente archivos ni salidas fuera de RUN.
`make clean RUN=sim-xxxxxxxx TECHNOLOGY=gf180` archiva esa ejecución
administrada en build/archive/gf180/<RUN>/run sin borrar ni sobrescribir
datos. RUN es obligatorio; resultados antiguos sin recibo, enlaces
ajenos o un destino de archivo ya existente se rechazan.
Se puede recuperar moviendo manualmente el directorio run al nombre
original sólo si ese destino no existe.

FPV usa el archivo SBY del proyecto. El ejemplo comprueba reset,
habilitación y retención del contador. Adaptar propiedades y lista
de archivos a tu diseño antes de utilizarlo.

Los objetivos floorplan, placement (place), cts, routing (route),
sta, drc, lvs, gdsii (gds) y all **fallan explícitamente sin generar resultados**: todavía no
hay proveedor OpenROAD/OpenSTA y flujo directo Open PDKs aprobados.
La instalación de Core no levanta estos gates. Los tests físicos
acotados de SKY130 no sustituyen un flujo completo. Consulta setup/VLSI.md.
