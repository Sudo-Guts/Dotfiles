# Digital VLSI — laboratorio físico directo (candidato)

La arquitectura aprobada usa Open PDKs como única fuente de datos
tecnológicos, con GF180MCU C primero y SKY130A HD después. Se mantienen
la cadena lógica V1–V4/V7.1, el catálogo C4, el diario C3 y los gates.
Desde Core Installation Release, ORFS queda experimental en el manifiesto
y no se instala automáticamente. Se conserva su infraestructura y cualquier
copia anterior. OpenROAD/OpenSTA y signoff quedan diferidos de Core, sin
aprobar sus gates. No se cambia el comportamiento físico de la plantilla ASIC.
Ver [entrega de Core](CORE_INSTALLATION_RELEASE.md).

## Proveedor independiente de OpenROAD

| Alternativa | Dictamen |
|---|---|
| VaultLink 26Q2-1164-g08f67ee5ec | API oficial ofrece Noble amd64 (63,800,256 B), campo mD5, no SHA-256 ni firma independiente. No se descargó/ejecutó el DEB. |
| Precision Innovations 2024-12-14 | Revisión anterior, Jammy/Debian11, digest ausente. No aprobado. |
| LibreLane AppImage 3.0.17 estable | Candidato principal: upstream publica hash SHA-256, arquitectura y manifiesto de herramientas. No exige ORFS. |
| Nix/caché LibreLane | Candidato documental con derivaciones fijadas y caché firmada; Nix no disponible. No se administra Nix en Workstation. |
| Compilar OpenROAD | No repetir la compilación previamente bloqueada. |

Candidato [LibreLane 3.0.17](https://github.com/librelane/librelane/releases/tag/3.0.17),
commit 64ef80802d3d189b476636d2a6b17888c03304ee. Se considera **sólo proveedor
de ejecutables en laboratorio**, nunca un segundo framework ni una
dependencia objetivo. La receta Nix
[openroad.nix de esa revisión](https://github.com/librelane/librelane/blob/64ef80802d3d189b476636d2a6b17888c03304ee/nix/openroad.nix)
fija el código de OpenROAD y un parche.

| Dato | Valor |
|---|---|
| Asset | librelane-devshell-x86_64.AppImage |
| Bytes | 1,398,049,312 |
| SHA-256 publicado | c8ef5ae26b1fc53dd1dd30fe2f1a1da6ab0fdf471dd5a94c2b85d2b3db36833c |
| tool_versions.txt SHA-256 publicado y **verificado localmente** | 41ade13f64bd921504ac7c94ee85ae03f378852d9fad74714de9b5266bc9d503 |
| OpenROAD | 2026-02-17, dcf36133a369abc8f3c5e5738cd4d82e4903c0e0 + 1 parche |
| OpenSTA | 2026-02-14, 857316ff001b2a8dbbdc5996944d08a6d38c87ab + 2 parches |
| Magic | 8.3.623 + 1 parche |
| KLayout | 0.30.7 + 2 parches |
| Netgen | 1.5.316 |
| Python / Tcl | 3.13.9 + 3 parches / 8.6.16 |

Se descargó sólo el manifiesto de 716 bytes y se comprobó su digest.
No se descargó el AppImage de 1.4 GB ni se ejecutó. El entorno actual
Debian 13 no dispone de OpenROAD, STA o verificadores nativos; la prueba
de aislamiento bwrap con namespace de red falló con
`Failed to create NETLINK_ROUTE socket: Operation not permitted`.
No se repitió con controles reducidos. La documentación oficial del
AppImage describe restricciones de user namespaces en Noble; **no
desactivar AppArmor, sysctl, seccomp o permisos de seguridad**.
Usar una VM aislada con soporte de ejecución autorizado. Si no se
dispone de él, detener. No cambiar las versiones de Core al evaluar
este candidato; incluidos Yosys, KLayout/Wheel y el resto de OSS-1
permanecen como estaban.

## Datos tecnológicos verificados

Se activaron nuevamente, en HOME/XDG temporales y mediante C4, los ocho
assets fijados en setup/pdk-assets.conf (revisión
2fdf40d5736413bb321c31418462aefc17b919b8). No se copiaron vistas ORFS. Se comprobó de nuevo la huella C4 de
ambos payloads después de las auditorías; permanecen intactos.
El PDK ya ofrece `libs.tech/librelane/config.tcl` y otro config por SCL:
son datos upstream de tecnología, no se ejecuta LibreLane como flujo.
Se leen en un proceso Tcl y se validan rutas de LEF, Liberty, GDS,
CDL, Verilog, tech LEF, tracks, RCX, mapas y decks.

| Vista | GF180 C 9t5v0 TT | SKY130A HD TT |
|---|---:|---:|
| Liberty nominal | 229 | 428 |
| LEF | 229 | 445 |
| GDS estructuras (incl. auxiliares) | 230 | 446 |
| CDL subcircuitos | 229 | 437 |
| Verilog módulos (incl. auxiliares) | 298 | 446 |

Todas las celdas Liberty aparecen en LEF/GDS/CDL/Verilog de su mismo
PDK. No se requiere igualdad de los recuentos de auxiliares. No se ha
validado geometría, ni LVS, ni comportamiento recién mapeado.
Se identificó en GF180 una discrepancia LEF/CDL de endcap: VNW/VPW
están en CDL, no en LEF. No modificar los maestros ni omitir pines:
verificar conexión/extracción/LVS con el PDK y herramientas reales.

| Dato de flujo | GF180 C | SKY130A HD (sólo inspección) |
|---|---|---|
| Site | GF018hv5v_green_sc9 | unithd |
| Alimentación | VDD/VNW, VSS/VPW | VPWR/VPB, VGND/VNB |
| Routing señal | Metal2–Metal5 | met1–met5 |
| Buffer raíz CTS | gf180mcu_fd_sc_mcu9t5v0__clkbuf_16 | sky130_fd_sc_hd__clkbuf_16 |
| RCX nominal | rules.openrcx.gf180mcuC.nom | rules.openrcx.sky130A.nom.calibre |
| Tracks | tracks.info de la propia SCL | tracks.info de la propia SCL |

Open PDKs GF180 incluye múltiples decks Ruby y parámetros de variant C
(5LM, 9K, MIM B). Los decks no se inventan ni se mezclan.
Se reutiliza el archivo de exclusiones de síntesis del PDK; el
laboratorio rechaza tipos mapeados prohibidos. La lista PNR es
una entrada aparte a considerar antes de certificar el resizer.

## Laboratorio sin ORFS

`tests/vlsi/direct/` tiene Makefile pequeño, auditoría, Tcl candidatos
por etapa y controles de reportes. No se integra con `dotfiles eda openroad` ni con los targets productivos
de ASIC. Solamente la
auditoría/inspección y sus tests de contrato se ejecutaron en este
entorno. Se instrumentaron los argumentos Tcl de RC/PG/PDN a partir
del PDK real (sin EDA), y seis pruebas de contrato comprobaron
reservas exclusivas, netlist excluida, registros GDS truncados,
reportes falsos y hash incorrecto. Los scripts PnR, CTS, OpenRCX,
stream-out, DRC y LVS
**no se han ejecutado con OpenROAD/KLayout real**. Los comandos y
opciones se contrastaron con las fuentes upstream y la configuración
real del PDK; falta validarlos en la revisión candidata.

```bash
# HOME dedicado con los assets C4 previamente preparados:
make -C tests/vlsi/direct audit DOTFILES="$PWD/bin/dotfiles" TECHNOLOGY=gf180
make -C tests/vlsi/direct audit DOTFILES="$PWD/bin/dotfiles" TECHNOLOGY=sky130
```

Los scripts por etapa usan una entrada de netlist Yosys del contador y
SDC de referencia (100 ns). Cada etapa crea una carpeta nueva y conserva
los archivos anteriores incluso al fallar. DONE indica que se guardaron
vistas, no signoff. CHECKED sólo indica que pasó el control elemental
del reporte. No autoriza promoción de los gates. La secuencia prevista:
floorplan/PDN/tap, placement, CTS, global/detailed route y fill, STA
extraída (SPEF), GDS, DRC y LVS.

### Reutilización upstream

Se verificó el script independiente
[stream_out.py](https://github.com/librelane/librelane/blob/64ef80802d3d189b476636d2a6b17888c03304ee/librelane/scripts/klayout/stream_out.py),
blob Git 9553cfbc72a95307246839f7fd2761e89095f8f6, SHA-256
0c8cf2732cb72091e25189fbca24d15790f368453f8035db1882b1d5939e994d.
No se copia ni reimplementa. En la VM, obtenerlo del commit exacto
y verificar el hash; el laboratorio espera su ruta absoluta (sin
descargar nada). Usa pya y click de un runtime verificado.
El stream-out recibe los LEF, mapa, .lyt/.lyp y GDS del mismo PDK.
DRC utiliza gf180mcu.drc con variant=C y decks=all. LVS usa
gf180mcu.lvs con parámetros explícitos C, CDL de la netlist física
y maestro CDL de Ciel; no se confía en un rc=0 sin mensaje de match.

## Validación externa

1. VM Noble x86_64 o entorno de ejecución autorizado, usuario normal,
   HOME aislado, sin Workstation montada. Para AppImage, 8 GiB RAM
   mínimo según documentación; recomiendo 16 GiB y 30 GiB libres para
   el laboratorio, estimación de almacenamiento. No hace falta compilar.
   Revisar procedencia, SHA-256 publicado y tamaño antes de ejecutar
   el AppImage en una VM; comprobar que puede ejecutarse sin modificar
   controles del kernel. Si falla, detener. No adoptar el programa
   como proveedor instalado hasta validar también el closure.
2. Confirmar OpenROAD/OpenSTA/Magic/KLayout/Netgen mediante sus
   versiones reales, bibliotecas y SHA-256 de ejecutables en el
   runtime proporcionado. Registrar artefacto padre, manifiesto,
   rutas y parches. No utilizar PATH global: entrar en la sesión de
   laboratorio del proveedor, llamar cada ejecutable de forma explícita.
3. Preparar OSS-1 y los PDK mediante C4 en HOME aislado (procedimiento
   de [NOBLE_VLSI_VALIDATION.md](NOBLE_VLSI_VALIDATION.md), sólo módulos
   oss-cad, pdk-gf180 y pdk-sky130; no necesita ORFS). Copiar la plantilla
   ASIC en un proyecto temporal con RTL/SIM del contador de tests/vlsi;
   ejecutar el `check TECHNOLOGY=gf180` previamente validado y conservar
   mapped.v, las dos pruebas LEC y GLS. Preferir lab.sh counter gf180, que conserva proyecto/proofs y prepara
   RUN/input/mapped.v, input/counter.sdc e input.sha256. El runner exige
   esos hashes antes de ejecutar una etapa. Para la receta actualizada
   consulta [CORE_COMPLETION.md](CORE_COMPLETION.md).
4. Ejecutar etapas manualmente o con Make. El laboratorio exige rutas
   absolutas y SHA-256 del ejecutable local para detectar desviaciones.
   El hash local no sustituye el digest oficial ni la revisión del
   closure. El script no adopta ejecutables externos en Core.
   Ejemplo de ejecución en la VM, **después** de verificar el proveedor:

```bash
# REPO, RUN y STREAM_SCRIPT previamente fijados y comprobados;
# RUN/input/mapped.v e input/counter.sdc ya preparados.
export DOTFILES="$REPO/bin/dotfiles" TECHNOLOGY=gf180 RUN
export OPENROAD_EXE KLAYOUT_EXE PYTHON_EXE STREAM_SCRIPT
export OPENROAD_SHA256 KLAYOUT_SHA256 PYTHON_SHA256
make -C "$REPO/tests/vlsi/direct" floorplan
make -C "$REPO/tests/vlsi/direct" placement cts routing sta
make -C "$REPO/tests/vlsi/direct" gds drc lvs
```

   `make all` del laboratorio ejecuta la misma secuencia sin paralelismo,
   deteniéndose ante errores. No ejecutar targets simultáneos sobre
   el mismo RUN; conservar etapas incompletas y usar otra ejecución.
5. Revisar resultados reales: PG conectado incluyendo body pins,
   CTS con sinks/clock, routing sin nets pendientes, GDS top correcto,
   SPEF extraída (no estimación), STA setup/hold y caminos restringidos.
   LEC RTL vs design.v posruta y GLS con modelos de la misma biblioteca.
   Detectar celdas físicas sólo tras comprobar su función, nunca
   eliminar masters o blackboxes para forzar PASS. SDF pendiente.
   DRC completo cero, LVS match con pines, prueba negativa de cada
   verificador (regla violada/conexión alterada). Magic y Netgen deben
   probar también DRC/extracción/LVS sobre el mismo GDS/CDL Ciel:
   magicrc y setup.tcl de la variante exacta (sección 6 de la guía
   Noble anterior). No afirmar signoff de foundry.
6. Sólo después de evidencia GF180 C, adaptar comandos para SKY130A HD
   con sus propios tech/RCX/decks. Validar contador y conservar negativas.
   Recién entonces evaluar retirar la infraestructura experimental ORFS,
   actualizar la plantilla ASIC y promover gates explícitamente. ORFS
   ya no se selecciona al instalar Core.

No se instala nada en Workstation, no se usa /opt y no se levanta ningún
gate durante el laboratorio.
