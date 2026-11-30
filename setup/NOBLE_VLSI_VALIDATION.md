# V5–V7 — validación física pendiente en VM Noble

Esta receta es de validación, no un instalador de Core. No modifica los
gates ni adopta ejecutables externos. Se conserva Ubuntu 24.04.5 x86_64
como objetivo; la última prueba de LEC mapeada/GLS fue en Debian 13.
No repetir el build bloqueado por la revisión de seguridad de V0.1 ni
la descarga APT bloqueada en V6 dentro del mismo sandbox.

## 1. Entorno

VM desechable Ubuntu 24.04.5 amd64, Python 3.12, glibc 2.39, usuario normal
para EDA, HOME exclusivo y snapshot previo. Sin montajes de Workstation,
sin credenciales, sin Docker obligatorio. Recomiendo 4 vCPU, 16 GiB RAM
y 100 GiB libres para la compilación, toolchains descargados, runfiles,
dos PDK y resultados; estimación conservadora, no medición. Comenzar con
dos trabajos; no asignar 16 GiB a la laptop física de 8 GiB. Usar otra
máquina/VM con recursos suficientes. La ejecución de la VM requiere
conectividad autorizada, CA confiables, política de egress y revisión
de cualquier telemetría antes de construir. Fallos TLS/egress se
reportan, no se desactivan restricciones.

Registrar /etc/os-release, uname -m, getconf GNU_LIBC_VERSION, python3
--version, free -h, df -h, dpkg-query -W y política de APT (repositorios
firmados Noble incl. universe). Sólo en la VM, revisar candidatos y
preparar dependencias:

```bash
apt-cache policy magic klayout netgen-lvs python3-venv libxml2
sudo apt-get install --no-install-recommends \
  libc6-dev libxml2 libtinfo6 zlib1g libstdc++6 \
  ca-certificates curl git build-essential make pkg-config \
  python3 python3-venv python3-pip tcl tcllib time perl bash \
  unzip xz-utils zstd file binutils magic klayout netgen-lvs gtkwave
```

Los primeros paquetes son los requisitos de Bazel para Noble de
[DependencyInstaller.sh fijado](https://github.com/The-OpenROAD-Project/OpenROAD/blob/93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b/etc/DependencyInstaller.sh).
Los demás preparan la validación ORFS, archivos y verificadores.
Resolver faltantes mediante APT firmado dentro de la VM, registrar
versiones y bibliotecas dinámicas; no asumir minimalidad exhaustiva.
No ejecutar setup.sh ni DependencyInstaller.sh de ORFS: su versión
instala también Docker y cambia fuentes APT. No aplicar alternativas
globales de bibliotecas, Python ni glibc.

## 2. OpenROAD/OpenSTA y artefactos

Conservar esta combinación; no hay evidencia suficiente para cambiar
de revisión. VaultLink lista soporte Noble, pero no se obtuvo un
digest atado al SHA de ORFS. Precision Innovations 2024-12-14 es
anterior a Noble y al flujo fijado; ni ese paquete ni un tag mutable de
contenedor prueba compatibilidad. Bazel-ORFS es una alternativa
documental de upstream que también necesitaría revisión de fuentes,
dependencias y conectividad. No se aprobó un binario.

| Componente | Identidad |
|---|---|
| ORFS | 8ba54e723175036fbe1a3541c7a1141cfc4f83b9 |
| Árbol ORFS | 66e66aa43361689b1709926e837cf2b8d2623e71 |
| OpenROAD | 93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b |
| OpenSTA gitlink openroad/sta | 39f9dec68a07d658b38d7d99a493479e077c1c30 |
| MODULE.bazel.lock SHA-256 | 4f90db4ebd892c01a3f39ace7542ba49306908420c08d040b13c3d5ae34e009b |
| Bazel | 9.3.2, linux-x86_64 SHA-256 2e14c55c298752d71e8a0bbd762665ffce5966c9ad00ec5d1a8b82a58e7bfa06 |
| Yosys/ABC | OSS-1 exacto de artifacts.conf (Yosys 0.71+140) |
| Python ORFS | etc/requirements-pip_lock.txt y requirements-common_lock.txt del árbol ORFS |

En la VM y sólo después de aprobar conectividad/dependencias del build,
obtener [Bazel oficial](https://github.com/bazelbuild/bazel/releases/tag/9.3.2)
y comprobar su SHA-256 antes de ejecutarlo. Obtener el checkout oficial
OpenROAD, verificar HEAD, estado y gitlinks de submódulos, comprobar lock.
El procedimiento de upstream para la revisión exacta está en
[Build.md](https://github.com/The-OpenROAD-Project/OpenROAD/blob/93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b/docs/user/Build.md)
y [Bazel.md](https://github.com/The-OpenROAD-Project/OpenROAD/blob/93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b/docs/user/Bazel.md).
Ejemplo de los comandos una vez aprobada esa revisión (en un directorio
de laboratorio, no el repositorio Dotfiles):

```bash
git clone --no-checkout https://github.com/The-OpenROAD-Project/OpenROAD.git OpenROAD
cd OpenROAD
git checkout --detach 93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b
git submodule update --init --recursive
test "$(git rev-parse HEAD)" = 93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b
test "$(git -C openroad/sta rev-parse HEAD)" = 39f9dec68a07d658b38d7d99a493479e077c1c30
test -z "$(git status --porcelain)"
git submodule status --recursive
printf '%s  %s\n' 4f90db4ebd892c01a3f39ace7542ba49306908420c08d040b13c3d5ae34e009b MODULE.bazel.lock | sha256sum -c -
# BAZEL es la ruta absoluta al binario 9.3.2 previamente verificado.
"$BAZEL" --version
set -o pipefail
"$BAZEL" build --config=release --lockfile_mode=error --jobs=2 \
  --//:platform=cli //:tarfile 2>&1 | tee build-openroad.log
sha256sum bazel-bin/packaging/openroad.tar
tar -tf bazel-bin/packaging/openroad.tar > openroad-tar-entries.txt
```

Verificar que todos los submódulos estén en su gitlink (sin +, - o U).
No actualizar el lock para lograr un build. Guardar log, commit/tree,
lock, Bazel, dependencias, tamaño, SHA del tar y listado. Inspeccionar
estructura, enlaces efectivos y límites; extraer mediante C4 en un
nuevo destino de la VM, sin instalar en /opt ni /usr/local. Si C4
rechaza runfiles, revisar el formato con upstream, nunca relajar el
extractor. La huella de un tar construido localmente identifica
ese resultado, no es digest oficial ni prueba bit-a-bit. Con la
ruta extraída, comprobar `openroad -version`, `file`, `ldd` (sin
dependencias faltantes), `openroad -no_init -exit <prueba.tcl>`.
La prueba Tcl debe consultar los comandos STA (read_liberty,
read_spef, report_checks), ejecutar un diseño real y revisar tiempos.
OpenSTA integrado no exige un segundo sta si el flujo no lo llama;
verificar también OPENSTA_EXE si algún target de la revisión lo usa.

## 3. Preparar el runtime ORFS sin activar Core

En un clon limpio dev del repositorio Dotfiles dentro de la VM, guardar
el SHA y usar HOME/XDG exclusivamente de laboratorio (rutas sin espacios
para ORFS). En esta sesión de prueba se permiten activar sólo los
artefactos existentes C4; no se ejecuta dotfiles install/update ni
se modifica setup/vlsi-gates.conf.

```bash
repo=$(pwd -P)
lab=$(mktemp -d "$HOME/guts-vlsi.XXXXXX")
mkdir "$lab/home"
export HOME="$lab/home" XDG_STATE_HOME="$lab/state" XDG_CONFIG_HOME="$lab/config"
export XDG_DATA_HOME="$lab/data" XDG_CACHE_HOME="$lab/cache"
(
  cd "$repo"
  source lib/common.sh
  source lib/platform.sh
  source lib/state.sh
  source lib/links.sh
  source lib/artifacts.sh
  for m in oss-cad orfs pdk-gf180 pdk-sky130; do
    dotfiles_artifact_install "$m"
  done
)
orfs=$("$repo/bin/dotfiles" eda orfs-path)
# La copia permite que ORFS escriba sus temporales sin modificar el payload.
cp -a "$orfs" "$lab/orfs"
python3 -m venv "$lab/runtime"
"$lab/runtime/bin/python" -m pip install --require-hashes --only-binary=:all: \
  -r "$lab/orfs/etc/requirements-pip_lock.txt"
"$lab/runtime/bin/python" -m pip install --require-hashes --only-binary=:all: \
  -r "$lab/orfs/etc/requirements-common_lock.txt"
"$lab/runtime/bin/python" -m pip check
"$lab/runtime/bin/python" -c 'import klayout.db as k; assert k.__version__ == "0.30.13"'
```

Si no hay wheel compatible con CPython 3.12 o falta hash, detener y
documentar: no permitir sdists, cambiar el lock ni usar el Python global.
Pip-lock y common-lock provienen del árbol ORFS verificado. Guardar pip
freeze y hashes de wheels. Usar un wrapper de Yosys que delegue en
`dotfiles eda yosys` con argumentos intactos, sin activar PATH de OSS
ni combinar LD_LIBRARY_PATH:

```bash
mkdir "$lab/bin"
cat > "$lab/bin/yosys" <<'WRAPPER'
#!/bin/bash
exec "$GUTS_DOTFILES" eda yosys "$@"
WRAPPER
chmod 700 "$lab/bin/yosys"
export GUTS_DOTFILES="$repo/bin/dotfiles"
"$lab/bin/yosys" -V
"$lab/bin/yosys" -p slang_version
```

El wrapper se usa sólo en la VM. Se conserva la divergencia con el
gitlink Yosys del ORFS; si el flujo necesita su fork, documentar el
comando incompatible y reevaluar la combinación, no ocultar el fallo.

## 4. Coherencia de tecnología: dos conjuntos explícitos

- **Ciel**: GF180MCU C 9t5v0 TT, SKY130A HD TT. LEC/GLS validados
  con sus propios Liberty/Verilog. Para Magic, Netgen y decks, usar el
  mismo payload, variante, GDS/CDL y archivos de configuración.
- **ORFS**: usar sólo LEF, Liberty, GDS, CDL, tech, RC y scripts
  del mismo árbol vendorizado para cada ejecución física. SKY130hd
  incluye decks Python propios. GF180 9t 5LM_1TM 9K 5v0 TC corresponde
  nominalmente a C (5LM, 9K, MIM B), pero NO equivale al PDK Ciel:
  227/229 celdas con geometría distinta. Su config.mk público ni
  declara KLAYOUT_DRC_FILE ni KLAYOUT_LVS_FILE ni CDL_FILE. El
  Makefile de ORFS escribe textos "not supported on this platform"
  en esos casos y puede devolver 0; nunca contarlos como DRC/LVS.
  El deck Ciel C tiene DRC Ruby y LVS Ruby/Python, no una validación
  de las vistas de ORFS. Para signoff GF180 se requiere desarrollar
  una plataforma coherente derivada de Ciel C (todos los LEF/LIB/GDS/
  CDL, pines alimentación, layer maps, PDN/tap/fill, RC y decks) y
  validar su correspondencia y reglas, o conseguir un conjunto
  ORFS GF180 con decks y vistas compatibles verificados. No mezclar
  celdas Ciel con GDS/LEF ORFS ni renombrar un PDK para hacerlos coincidir.

## 5. Bring-up del contador con ORFS

Se agregaron configs candidatos en tests/vlsi/orfs para GF180 y SKY130;
usan un SDC con entradas/salidas restringidas y periodo conservador
de 100 ns. Floorplan/densidad son candidatos iniciales, no resultados.
NO se ejecutaron en este entorno. El siguiente comando produce una
ejecución aparte por tecnología. OPENROAD es la ruta absoluta al
binario extraído, inspeccionado y verificado de la sección 2.

```bash
for tech in gf180 sky130; do
  run=$(mktemp -d "$lab/$tech.XXXXXX")
  args=(
    "DESIGN_CONFIG=$repo/tests/vlsi/orfs/$tech.mk"
    "GUTS_COUNTER_DIR=$repo/tests/vlsi"
    "WORK_HOME=$run"
    "FLOW_VARIANT=base"
    "OPENROAD_EXE=$OPENROAD"
    "YOSYS_EXE=$lab/bin/yosys"
    "PYTHON_EXE=$lab/runtime/bin/python"
    "NUM_CORES=2"
  )
  make -C "$lab/orfs/flow" "${args[@]}" check-openroad check-yosys
  make -C "$lab/orfs/flow" "${args[@]}" all 2>&1 | tee "$run/flow.log"
  # GF180 no tiene decks públicos aprobados, NO ejecutar objetivos
  # placeholder como pruebas de signoff.
  if [[ "$tech" == sky130 ]]; then
    make -C "$lab/orfs/flow" "${args[@]}" drc lvs 2>&1 | tee "$run/verify.log"
    python3 "$repo/tests/physical-reports.py" "$run" sky130hd
  fi
done
```

Usar `set -Eeuo pipefail` en la sesión de ejecución; no continuar tras
errores. Conservar resultados/objetos/reportes/logs por etapa y revisión.
Para el resultado final exigir GDS, DEF, ODB, V, SDC, SPEF; revisar
que la extracción RC realmente ocurrió (no estimación), setup/hold WNS
>= 0 y TNS = 0, caminos restringidos, sin errores ni violaciones de
reporte; comprobar clocks y endpoints (no aceptar ausencia de caminos
como éxito). El verificador de reportes exige XML DRC sin violaciones,
contador 0, LVS positivo sin mismatch, GDS/netlist/SPEF no vacíos. No
certifica STA ni sustituye la inspección de la base LVS. Para el
contador final, hacer LEC RTL vs 6_final.v con modelos funcionales de
la Liberty usada por ORFS, sin blackboxes ni supresión arbitraria de
celdas. Si hay células de tap/decap sólo físicas, justificar y verificar
que no tienen contribución lógica antes de excluirlas. GLS con los
modelos correspondientes exactamente a esas celdas, aserciones de
reset/en/conteo y VCD. Si no hay modelos Verilog correspondientes,
bloquear GLS, no reutilizar los de Ciel sin correlación. SDF sigue
pendiente: el GLS funcional no acredita retardos.

## 6. Magic, KLayout y Netgen

En la VM, registrar versiones APT y ejecutables reales (no confundir
netgen-lvs con netgen de mallas). Validar por variante incluyendo
tech `magicrc`, `setup.tcl` y modelos de la misma biblioteca Ciel.
Empezar con una celda inversora del conjunto exacto, no un GDS ORFS.
Importar una copia de GDS en directorio aislado con
`dotfiles eda pdk-tool <variante> magic -dnull -noconsole -rcfile
<libs.tech/magic/variante.magicrc>`, comprobar tech name, `gds read`,
`load`, `drc check`, `drc catchup`, `drc count total`;
`extract all`, `ext2spice lvs`, `ext2spice`, guardar netlist.
Comparar con CDL de esa celda mediante
`dotfiles eda pdk-tool <variante> netgen-lvs -batch lvs
"<extraído> <top>" "<CDL> <top>" <libs.tech/netgen/setup.tcl> <reporte>`.
Verificar resultado de comparación real (no sólo rc); repetir con
una conexión/transistor alterado y exigir mismatch.

GF180 C: archivo real `libs.tech/klayout/tech/drc/gf180mcu.drc`,
opciones de la revisión documentadas en options.rb; KLayout >= 0.28.4
según README, usar un worker para primera prueba. Ejecutar ayuda y
luego sobre GDS propio de Ciel:
`klayout -b -r <deck> -rd input=<gds> -rd report=<lyrdb> -rd variant=C
-rd topcell=<top> -rd workers=1 -rd threads=2`.
Para LVS el runner de `libs.tech/klayout/tech/lvs/run_lvs.py` declara
`--layout`, `--netlist`, `--variant=C`, `--topcell`, `--run_dir`,
`--thr=2`; revisar dependencias Python antes de ejecutarlo y usar venv
con hashes. Comparar reportes positivos y negativos; ni añadir reglas
omitidas sin evidencia, ni reducir el deck para conseguir cero.
Validar GUI KLayout sobre copia de layout sólo si se requiere;
no forma parte de los requisitos gráficos de Core.

## 7. Criterio de promoción

No modificar gates hasta disponer de artefacto OpenROAD identificable,
runtime ORFS y resultados positivos/negativos de ambas tecnologías:
contador incorrecto rechazado por LEC/GLS, violación DRC detectada y
LVS mismatch real, STA con evidencia post-route, DRC/LVS cero/match del
contador correcto. Revisar artefactos, no únicamente stdout. Comprobar
ausencia de mutación de payload, ausencia de cambios globales y
repetición con una nueva ejecución. Publicar registros reducidos,
SHA/locks/versiones (no binarios o PDK completos). No declarar signoff
de foundry ni capacidad multi-corner a partir del smoke de un bloque
de cuatro bits y una sola esquina.
