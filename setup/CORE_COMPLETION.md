# Línea A — preparación de Core (informe anterior a Installation Release)

> Registro histórico. La plataforma vigente y los pasos de instalación se
> describen en [PLATFORM.md](PLATFORM.md).

La decisión posterior desacopla los gates físicos de la instalación general.
Para instalar o migrar, seguir [Core Installation Release](CORE_INSTALLATION_RELEASE.md).
Las evidencias y los bloqueos de operaciones físicas aquí registrados siguen vigentes.

Base 67a649fae3b62d6d9c15c8490b6695bcd3b42a28. Objetivo Noble 24.04 LTS.
Open PDKs es la única referencia del flujo directo. GF180 C y SKY130A HD
son obligatorios; no retirar ORFS ni promover los gates hasta comprobar
su sustitución. No se modifica Desktop ni Neovim.

## Evidencia de Línea A (Debian 13 x86_64)

- Laboratorio real: OSS-1 y ambos PDK verificados, reutilización sin
  descarga; smoke logical/pdk/asic y counter de las dos familias OK.
  Se preservaron pruebas de equivalencia, GLS y huellas C4.
- Se corrigieron dos regresiones: la consulta NUL de Git bajo carga
  y bytecode SBY dentro de OSS-1. La recuperación C3 (16 pruebas)
  pasó después de corregir; el payload desviado se conservó aparte,
  se restauró su activador y se verificó una copia nueva.
- KLayout Python 0.30.13 con CPython 3.12.14 local: import real,
  lectura de geometría GF/SKY, GDS inválido rechazado y huella intacta.
  Python 3.13 del lab rechazado correctamente antes de instalar.
- Neovim 0.12.5, Tree-sitter CLI 0.27.0, Serie 0.10.1 y Fastfetch
  2.72.0 activados realmente por C4. Neovim: 9 pruebas funcionales
  y 1 omitida por ausencia de clang-format; contrato Mason en Lua
  satisfactorio sin descargas de paquetes. GCC/G++ 14.2, Python
  3.13 del sistema, Zsh 5.9 y Node 24 del runtime ejecutaron pruebas
  pequeñas. La preparación explícita del editor se limitó a 240 s:
  36 de los 40 plugins coincidieron exactamente con lazy-lock.json;
  no se completaron telescope.nvim, telescope-ui-select.nvim,
  trouble.nvim y which-key.nvim. No se alcanzó una instalación
  completa de Mason. SSH: sólo identificación de versión.
- APT/Pacman, selección y persistencia opcional, recuperación,
  plataforma y CLI: pruebas aisladas con gestores simulados; no
  equivalen a instalar Noble, servir Apache/SSH o ejecutar Docker.
  AVR/RISC-V no están instalados en el ejecutor. Se comprobó
  documentalmente Noble (Universe para AVR/RISC-V), y soporte Noble
  del [proveedor Docker](https://docs.docker.com/engine/install/ubuntu/).
- Regresión Python: 184 casos satisfactorios y 1 omitido por
  clang-format, contando los casos nuevos sin duplicar reejecuciones.
  Instalación/actualización: 18 casos de la suite previa y el caso
  nuevo de selección persistente de todos los opcionales. También
  pasaron las pruebas shell de estado, CLI, enlaces y GNOME.
- OpenROAD/OpenSTA, Magic y Netgen no ejecutados. No se generó un
  GDS propio del contador ni se certificó DRC/LVS/STA de ningún bloque.

## Laboratorio: siguiente ejecución sin instalar Core

El laboratorio C4 no es un sandbox, no necesita sudo y no ejecuta
APT ni bootstrap. Usar sólo artefactos y scripts confiables, una
ruta sin espacios para los wrappers upstream de OSS CAD Suite y un
directorio nuevo privado. Requiere git, curl, Python, zstd, tar, make
y los comandos base; consultar los faltantes con `command -v`. Para
el wheel KLayout se requiere CPython 3.12 (Noble); Debian 13 por
defecto tiene 3.13 y debe rechazarlo. Los labs antiguos se completan
con `prepare`, sin reemplazar payloads ni crear recibos nuevos si no
es necesario.

En una sesión normal de usuario, con el repositorio dev verificado.
Si Workstation conserva v1.0.0, estas instrucciones solo aplican a
un entorno de pruebas desechable autorizado, no a la instalación
definitiva. Para migrar Workstation usar exclusivamente el repositorio
existente según CORE_INSTALLATION_RELEASE.md. Reservar espacio en disco (no tmpfs):

```bash
set -Eeuo pipefail
validation=$(mktemp -d "$HOME/guts-validation.XXXXXXXX")
git clone --branch dev --single-branch https://github.com/Sudo-Guts/Dotfiles.git "$validation/repo"
cd "$validation/repo"
git status --short --branch
git rev-parse HEAD
repo=$(pwd -P)
lab=$(mktemp -d "$HOME/guts-vlsi.XXXXXXXX")
for module in oss-cad pdk-gf180 pdk-sky130; do
  bash "$repo/tests/vlsi/lab.sh" "$lab" prepare "$module"
done
bash "$repo/tests/vlsi/lab.sh" "$lab" smoke asic
bash "$repo/tests/vlsi/lab.sh" "$lab" counter gf180 | tee "$lab/counter-gf180.log"
```

Ejecutar las órdenes sólo si las anteriores terminan correctamente
(usar `set -o pipefail` para tee). `verify <modulo>` es lectura de
recibo y huella C4. `smoke logical|pdk|asic` verifica huellas antes
y después incluso si falla una prueba. `counter gf180|sky130`
crea una ejecución nueva en runs, mantiene proyecto, pruebas LEC
y registros, y emite RUN sólo después de verificar los payloads.
La entrada y sus dos hashes quedan en RUN/input e input.sha256.
run-stage.sh comprueba ambas huellas antes de cada etapa, deteniéndose
si cambian. En Noble se puede comprobar también el wheel sin instalar paquetes
desde Dotfiles:

```bash
bash "$repo/tests/vlsi/lab.sh" "$lab" prepare klayout-python
gf=$(bash "$repo/tests/vlsi/lab.sh" "$lab" eda pdk gf180)
sky=$(bash "$repo/tests/vlsi/lab.sh" "$lab" eda pdk sky130)
bash "$repo/tests/vlsi/lab.sh" "$lab" eda klayout-python \
  "$repo/tests/vlsi/direct/inspect_geometry.py" "$gf" "$sky"
bash "$repo/tests/vlsi/lab.sh" "$lab" verify klayout-python
```

No sustituye la validación física. Si hay una huella
modificada, detener, conservar el payload y los respaldos de C3:
no borrar bytecode a ciegas ni fabricar un recibo. Para una prueba
nueva preferir otro laboratorio.

## Bloqueo que requiere una ejecución externa

No hay OpenROAD/OpenSTA, Magic, KLayout nativo, Netgen ni runtime de
contenedores/VM accesible en el ejecutor Debian 13; el intento anterior
de aislamiento bwrap fue rechazado. No repetirlo ni reducir seguridad.
VaultLink no publica SHA-256 del DEB Noble. La alternativa sigue siendo
[LibreLane 3.0.17 AppImage](https://github.com/librelane/librelane/releases/tag/3.0.17),
únicamente como proveedor de ejecutables del laboratorio, no como flujo.
No se cambia ninguna versión del catálogo Core. Se requiere una sesión
de laboratorio con aislamiento autorizado (VM Noble recomendada,
sin montajes de Workstation; 16 GiB RAM recomendados, no asignarlos a
la laptop de 8 GiB). Si no funciona con sus controles de seguridad,
detener; no cambiar AppArmor, seccomp, sysctl ni permisos del kernel.

En la VM o entorno externo autorizado, una vez preparado el lab y
comprobado el espacio disponible, descargar y verificar **antes de
ejecutar**:

```bash
mkdir -m 700 "$lab/provider"
app="$lab/provider/librelane-devshell-x86_64.AppImage"
curl --proto '=https' --proto-redir '=https' -fSL \
  https://github.com/librelane/librelane/releases/download/3.0.17/librelane-devshell-x86_64.AppImage \
  -o "$app"
test "$(stat -c %s "$app")" = 1398049312
printf '%s  %s\n' c8ef5ae26b1fc53dd1dd30fe2f1a1da6ab0fdf471dd5a94c2b85d2b3db36833c "$app" | sha256sum -c -
stream="$lab/provider/stream_out.py"
curl --proto '=https' --proto-redir '=https' -fSL \
  https://raw.githubusercontent.com/librelane/librelane/64ef80802d3d189b476636d2a6b17888c03304ee/librelane/scripts/klayout/stream_out.py \
  -o "$stream"
printf '%s  %s\n' 0c8cf2732cb72091e25189fbca24d15790f368453f8035db1882b1d5939e994d "$stream" | sha256sum -c -
chmod 700 "$app"
```

Usar `set -Eeuo pipefail`; si falla una comprobación, no ejecutar el
AppImage. El manifiesto y sus revisiones están en
[DIRECT_VLSI_VALIDATION.md](DIRECT_VLSI_VALIDATION.md).
Iniciar el AppImage normalmente según upstream en la sesión aislada.
No ejecutar LibreLane como controlador. Dentro de la sesión, fijar
REPO, LAB y RUN a las rutas reales previas (RUN de counter gf180);
registrar los ejecutables y sus versiones reales. No adoptar vías
arbitrarias ni sustituir los hashes de origen. El hash del ejecutable
local sólo detecta desviaciones en la prueba.

```bash
export HOME="$LAB/home" XDG_CONFIG_HOME="$LAB/config" XDG_STATE_HOME="$LAB/state"
export XDG_DATA_HOME="$LAB/data" XDG_CACHE_HOME="$LAB/cache"
export TMPDIR="$LAB/tmp" XDG_RUNTIME_DIR="$LAB/runtime"
export DOTFILES="$REPO/bin/dotfiles" TECHNOLOGY=gf180 RUN
export OPENROAD_EXE="$(command -v openroad)" KLAYOUT_EXE="$(command -v klayout)"
export PYTHON_EXE="$(command -v python3)" STREAM_SCRIPT="$LAB/provider/stream_out.py"
export OPENROAD_SHA256="$(sha256sum "$OPENROAD_EXE" | awk '{print $1}')"
export KLAYOUT_SHA256="$(sha256sum "$KLAYOUT_EXE" | awk '{print $1}')"
export PYTHON_SHA256="$(sha256sum "$PYTHON_EXE" | awk '{print $1}')"
"$OPENROAD_EXE" -version
sta -version
"$KLAYOUT_EXE" -v
"$PYTHON_EXE" -c 'import pya, click'
make -C "$REPO/tests/vlsi/direct" floorplan
make -C "$REPO/tests/vlsi/direct" placement cts routing sta
make -C "$REPO/tests/vlsi/direct" gds drc lvs
```

Comprobar de nuevo las huellas del laboratorio tras la ejecución física
(conservar los resultados también en caso de fallo):

```bash
for module in oss-cad pdk-gf180 pdk-sky130; do
  bash "$REPO/tests/vlsi/lab.sh" "$LAB" verify "$module"
done
```

Guardar logs, DEF/ODB/Verilog/CDL/SPEF y bases DRC/LVS, no sólo códigos
de salida. Confirmar setup/hold, rutas, power/body pins, top, negativos
DRC/LVS, prueba con Magic y Netgen, y LEC/GLS de la netlist posruta de
la misma tecnología. GF180 endcap presenta VNW/VPW en CDL pero no
en LEF ni en etiquetas GDS directas: comprobarlo con extracción/LVS.
Las etiquetas no demuestran conectividad interna. Después validar
SKY130A HD sin mezclar datos. Los scripts físicos sólo están habilitados
como candidatos GF180 en el laboratorio; no se han ejecutado con
OpenROAD. La plantilla productiva sigue con gates.

## Core y opcionales en Noble

La validación real de Core y opcionales en Noble permanece pendiente.
Los gates de las operaciones físicas no bloquean la entrega actual.
Preparar una VM Noble con grupos de sistema completos, APT firmado y repositorios
main/universe; comprobar `apt-cache policy` para las dependencias
antes de aplicar. Ejemplo de diagnóstico sin instalar ni actualizar
índices:

```bash
apt-cache policy python3 python3-venv tcl zstd magic klayout netgen-lvs \
  gcc-avr binutils-avr avr-libc avrdude gcc-riscv64-unknown-elf \
  binutils-riscv64-unknown-elf gdb-multiarch qemu-system-misc apache2 openssh-server
```

Si faltan índices, la disponibilidad es desconocida, no inexistente.
Docker requiere su repositorio firmado si se selecciona. Las pruebas APT y las selecciones son simuladas;
la instalación real de servicios y toolchains queda para esa VM.
El [informe D1](NOBLE_VALIDATION.md) documenta el postinst fontconfig
bloqueado por el mapeo de grupos, y V0.1/V6 documentan las restricciones
de red/compilación. No repetir esos intentos en el mismo aislamiento.

Tras revisar la revisión de Core Installation Release y resolver los demás
bloqueos de plan, en una VM desechable:
primero plan e instalación Core, repetir, doctor y check --nvim;
después seleccionar los opcionales explícitamente. Docker puede
configurar APT y activar el servicio; Apache y SSH pueden iniciarse
por postinst, nunca probarlos en Workstation por omisión.

- AVR: compilar un programa C de ATmega328P y comprobar ELF/objdump;
  no grabar hardware.
- RISC-V: compilar bare-metal RV32I con -march=rv32i -mabi=ilp32,
  inspeccionar ELF/objdump y probar el programa didáctico en QEMU;
  no compilar toolchains desde fuente para esta validación.
- Docker: versión de Engine/Buildx/Compose, contenedor de prueba
  de procedencia verificada en VM; no añadir al usuario al grupo docker.
- Apache y SSH: versión, configuración válida, servicio y acceso
  sólo loopback de VM, sin publicar puertos al exterior.
- Desarrollo: C/C++, Python/venv, Tmux, Btop, editor y Mason real;
  Kitty/Zen/Code GUI sólo en sesión gráfica de prueba, no en TTY.

## Migración desde v1.0.0

El commit 5549df1c51ae9f38a702b5b82e97d9e4306ab939 del tag v1.0.0
es antecesor de dev y su estado ya usa schema=4. Se comprobó plan en
clon temporal con ese commit aplicado y selecciones riscv, ssh, avr
y stm32: conservó selección, gnome histórico, SHA del estado, índice
y referencias Git; ambos gates bloquearon la aplicación en esa revisión.
La migración de la nueva entrega se describe en CORE_INSTALLATION_RELEASE.md.
En la instalación real, primero respaldo externo de configuraciones,
repositorios Zsh y estado/índice C3, revisar `git status --short --branch`
y origen. Con la revisión Core aprobada, avanzar únicamente por
fast-forward de un clon dev limpio; conservar las otras ramas/tags.
Si el clon está en otra rama, no ejecutar el updater antiguo ni cambiarla
automáticamente. Consulta la [migración del README](../README.md#migración-desde-v100-en-dotfiles).

Revisar plan, no aplicar si hay bloqueos ni usar --migrate-state para
eludirlos. Sólo con árbol limpio y autorización de aplicar, usar el
install de la revisión aprobada, repetir y doctor. Ante conflicto, no
reclamar propiedad de objetos ajenos, conservar respaldos y usar
`dotfiles backups` y `dotfiles restore <id> --dry-run` antes de restaurar
selectivamente. No se ha migrado Workstation.
