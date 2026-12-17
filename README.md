# GUTS Dotfiles

**Open Source Digital VLSI Development Environment** es la arquitectura
objetivo del proyecto. [Digital VLSI](setup/VLSI.md) documenta los proveedores,
pruebas reales y límites del flujo RTL-to-GDSII (GF180MCU y SKY130).
OSS CAD Suite, ambos PDK y los verificadores son obligatorios; no existen
flags `--with-asic` ni `--with-vlsi`. **Core se puede aplicar sin aprobar
OpenROAD/OpenSTA ni signoff físico** si satisface los demás requisitos.
Estas capacidades siguen diferidas; los gates físicos no cambian y ORFS
queda experimental, sin instalación automática. Esto no certifica una
instalación integral real en Noble ni un flujo RTL-to-GDSII validado.
Para Core ya instalado y afectado por el cambio de dispositivo tras
reinicio Btrfs, sigue [A5.6: integridad C3/C4](setup/INTEGRITY_A56.md),
sin reinstalar. Consulta la [guía de instalación y migración](setup/CORE_INSTALLATION_RELEASE.md)
y ejecuta `dotfiles plan` antes de aplicar. La
[guía del laboratorio físico](setup/CORE_COMPLETION.md) conserva las pruebas
y la validación externa pendiente.

Configuración personal para un entorno de desarrollo en Debian y Ubuntu. La
plataforma principal es Ubuntu 24.04.5 LTS (Noble); Arch sigue pendiente de
validar GHDL para instalar Core. Incluye Zsh, Kitty, Tmux, Neovim y VS Code.

## Qué incluye

- Configuración de Zsh, Kitty y Tmux; Btop, Fastfetch y Zen Browser.
- Serie para explorar el grafo de ramas y commits desde la terminal con `glpick`.
- Neovim con herramientas para C/C++, Python, Verilog/SystemVerilog y VHDL.
- Desde Neovim puedes compilar y ejecutar proyectos C/C++, depurar C/C++ y Python, y simular proyectos HDL.
- Kitty como terminal obligatoria; la personalizacion de GNOME queda separada de Core.
- Opciones de instalación para AVR/ATmega, RISC-V, Docker, Apache y OpenSSH.

En C/C++, el estilo predeterminado usa dos espacios, llaves en la misma
línea y conserva firmas y llamadas sin dividirlas por longitud. Alinea los
`break;` directos de cada caso con `case` o `default`. Se aplica al guardar o con
`Espacio cf`; un `.clang-format` o `_clang-format` del proyecto tiene prioridad.
La alineación de `break;` es un ajuste de Neovim, no de `clang-format` al ejecutarlo solo.

## Núcleo y componentes opcionales

El entorno está orientado al desarrollo HDL. Una instalación normal incluye
Verilog/SystemVerilog, VHDL, Python y C/C++; no requieren flags adicionales.

| Parte del núcleo | Herramientas incluidas |
|---|---|
| Terminal y Git | Zsh, Oh My Zsh y sus plugins, Kitty, Git, GitHub CLI, Serie y Tmux |
| Utilidades | ripgrep, fd, fzf, tree, portapapeles X11/Wayland, Btop, Fastfetch e Iosevka Nerd Font |
| C/C++ | GCC/G++, Make, CMake, Ninja, Bear, clangd, clang-format, GDB y CodeLLDB |
| HDL | Icarus Verilog/vvp, GHDL, GTKWave, Verible, VHDL LS, VSG y Verilator |
| Digital VLSI | OSS CAD Suite (Yosys, ABC, SBY, EQY, Z3, Slang, GHDL), GF180MCU, SKY130, KLayout Python, Magic, KLayout y Netgen; OpenROAD/OpenSTA y signoff diferidos; ORFS experimental |
| Python | Python 3, soporte para entornos virtuales, Pyright, Ruff y debugpy; Node/npm para Pyright |
| Editores | Neovim con Oil (explorador), VS Code, parsers de Tree-sitter y herramientas auxiliares para Lua y shell |
| Navegador | Zen Browser |

AVR, RISC-V, Docker, Apache y OpenSSH son opcionales y se añaden mediante
`--with-avr`, `--with-riscv`, `--with-docker`, `--with-apache` y `--with-ssh`.
Su selección se conserva al repetir `install` o ejecutar `update`; omitir un
flag no desinstala ni desactiva un componente ya seleccionado.

GNOME sobre Wayland es el escritorio de referencia, pero su personalizacion
es independiente de Core. HDL y Python forman parte del nucleo, por lo que
no existen `--with-hdl` ni `--with-python`.

Los módulos, sus dependencias, los paquetes APT y los comandos de diagnóstico
se declaran en `setup/modules.conf`. El instalador y `doctor` usan esa misma
selección. El inventario y las reglas de mantenimiento se explican en
[setup/README.md](setup/README.md).

## Proyecto ASIC

La [plantilla ASIC](templates/ASIC/README.md) ofrece objetivos Make independientes
para lint, simulación, FPV, síntesis, LEC genérica y mapeada, GLS funcional,
check, visualización y archivo de resultados. Invoca
`dotfiles eda` sin alterar PATH ni bibliotecas globales. Los objetivos físicos
fallan explícitamente hasta validar el proveedor y los decks. No sustituye
configuraciones de proyectos existentes. El [laboratorio físico directo](setup/DIRECT_VLSI_VALIDATION.md)
usa exclusivamente datos de Open PDKs y no habilita estos objetivos.

## Instalación

El preflight identifica Arch, Ubuntu y Debian antes de escribir estado o enlaces
y antes de sincronizar Git. APT conserva la instalacion Ubuntu/Debian. El
backend Pacman y el catalogo Arch estan implementados con pruebas simuladas;
`install` y `update` Core en Arch siguen bloqueados porque GHDL es obligatorio
y su proveedor no esta aprobado y validado. `link` sigue disponible con sus
respaldos. Las derivadas no se habilitan mediante `ID_LIKE`.
Consulta [plataforma y preflight](setup/PLATFORM.md) para los requisitos,
la matriz de comandos y las pruebas; [gestion de paquetes](setup/PACKAGES.md)
explica las equivalencias, los pendientes y la politica Pacman. El usuario
mantiene Arch actualizado explicitamente; el bootstrap solo pide paquetes
faltantes, sin refrescar la base ni actualizar el sistema.

La preparacion del sistema y sus repositorios corresponde a Workstation.
Requiere Git antes de clonar y acceso a Internet para la instalacion real.
Usa el directorio de proyectos previsto, o una ruta absoluta de tu eleccion,
sin reemplazar un clon existente. Ejecuta primero la planificacion como usuario
normal.

```bash
git clone --branch dev https://github.com/Sudo-Guts/Dotfiles.git "$HOME/.dotfiles"
cd "$HOME/.dotfiles"
bash bin/dotfiles plan
```

`plan` muestra los requisitos, seleccion, proveedores locales, versiones,
restricciones ABI, destinos y posibles conflictos. Acepta los mismos flags
que `install`, pero no instala, escribe estado, actualiza indices, solicita
sudo ni consulta el remoto. Un codigo 0 indica que no se detectaron bloqueos;
los avisos no certifican compatibilidad. Un codigo 1 requiere revisar los
bloqueos o el error indicado. Ver [preflight](setup/PLATFORM.md).

Una vez resueltos los requisitos y autorizada la instalacion:

```bash
bash bin/dotfiles install
```

Abre una terminal nueva al terminar. Si el instalador reemplaza una configuración existente, guarda una copia de respaldo junto al archivo original. No ejecuta una actualización general del sistema.

Desde C3 los respaldos de enlaces y claves Git se indexan antes de los
cambios. Consulta `dotfiles backups` para localizar un registro y
`dotfiles restore <id> --dry-run` para comprobar una recuperacion sin
escribir. La restauracion explicita solo actua sobre el objeto solicitado;
no sobrescribe cambios posteriores en conflicto. Consulta
[propiedad y recuperacion](setup/RECOVERY.md).

La preparación de Neovim usa cachés temporales para evitar bloqueos de Tree-sitter
dejados por una ejecución interrumpida. Las elimina al terminar o fallar;
plugins, herramientas y parsers permanecen en sus rutas de datos habituales.

Los parsers se compilan de uno en uno durante la preparación explícita. Abrir
Neovim no descarga plugins, herramientas ni parsers. Actualizar un plugin desde
Lazy tampoco recompila parsers. Las versiones previstas están fijadas en el
repositorio; el instalador trabaja con una copia temporal del lockfile.

Al repetir `install`, se conservan los paquetes disponibles. Si Neovim ya tiene
sus plugins, herramientas y parsers completos, una comprobación local evita
restaurarlos o descargarlos de nuevo. Si solo faltan herramientas o parsers,
se conservan los plugins que coinciden con el lockfile.

Oh My Zsh y sus tres plugins externos tienen commits exactos declarados en
`setup/zsh-revisions.conf`. Se comprueban origen y cambios locales antes de
aplicar; no se fuerza un checkout ni se reemplaza un repositorio ajeno.
La preparacion explicita del editor registra recibos y desviaciones Mason
en el estado local. Ver [reproducibilidad](setup/REPRODUCIBILITY.md).

`update` sincroniza la rama y aplica las versiones previstas por esa revisión.
APT comprueba cada paquete seleccionado una sola vez por ejecución y comparte
el refresco del índice; Docker lo vuelve a invalidar únicamente si cambia su
configuración de repositorio. No se ejecuta una actualización general del sistema.

Para añadir componentes opcionales:

```bash
dotfiles install --with-avr
dotfiles install --with-riscv
dotfiles install --with-docker
dotfiles install --with-apache --with-ssh
```

El shell predeterminado solo cambia si se solicita con `--change-shell`.

### GNOME y Core (C2)

`plan`, `install`, `update` y `doctor` no seleccionan la integracion GNOME
ni consultan o modifican sus preferencias. Core no necesita una sesion
grafica activa, GSettings, GNOME Shell, Wayland ni un bus grafico para sus
operaciones. Kitty se conserva como herramienta obligatoria.

El alias `--with-gnome` sigue aceptandose, con un aviso de que no tiene
efecto. El campo historico `gnome=0|1` se conserva en el estado, pero no
autoriza cambios graficos ni se actualiza al detectar una sesion. Los atajos
existentes, incluido el antiguo atajo de Kitty, se dejan intactos. No se
requiere migrar el formato de estado por C2.

El instalador interno `setup/modules/gnome.sh` sigue suspendido.
El perfil B3.1 se gestiona con `bin/dotfiles-desktop`, desde el clon, en una
sesión Ubuntu GNOME Shell 46 con Ubuntu Dock. Usa los esquemas GSettings
para validar los valores y dconf para aplicarlos. Tiling Assistant aporta
los márgenes cuando su esquema contiene las claves correspondientes.

```bash
~/.dotfiles/bin/dotfiles-desktop apply
~/.dotfiles/bin/dotfiles-desktop verify
~/.dotfiles/bin/dotfiles-desktop revert
```

Los módulos de `config/gnome/` definen el dock, los espacios de trabajo,
el panel y el tiling. `verify` solo lee los valores efectivos. Antes de
escribir, `apply` respalda las claves que requieren cambios en
`${XDG_STATE_HOME:-$HOME/.local/state}/guts-desktop/gnome/active.json`.
Una segunda aplicación conserva ese respaldo. `revert` restablece los
valores anteriores o vuelve al valor heredado donde no había un ajuste
explícito. Si alguna clave respaldada cambió después, la reversión indica
el conflicto y conserva el respaldo. Una reversión exitosa archiva el
respaldo en el mismo directorio.

Prueba de integración con una base dconf y un bus D-Bus temporales:
`bash ~/.dotfiles/tests/gnome-desktop.sh`.

#### Extensiones del perfil Desktop (B3.2)

```bash
~/.dotfiles/bin/dotfiles-desktop apply extensions
~/.dotfiles/bin/dotfiles-desktop verify extensions
~/.dotfiles/bin/dotfiles-desktop revert extensions
```

B3.2 usa el perfil B3.1 aplicado y una sesión GNOME Shell 46 sobre Wayland.
El manifiesto `config/gnome/extensions/manifest.toml` fija los ZIP oficiales,
sus versiones, compatibilidad y SHA-256. La instalación verifica el ZIP y
sus metadatos, compila los esquemas incluidos e instala las dos extensiones
en `${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions`.
Los ajustes de cada extensión están en `config/gnome/extensions/settings/`.

En la primera instalación, el código de salida `2` indica que GNOME Shell
aún debe descubrir los archivos en un nuevo inicio de sesión. Después,
`verify extensions` comprueba archivos, ajustes, versión, estado activo y
errores por extensión. Space Bar muestra los nombres de B3.1 y conserva el
indicador nativo. B3.2 se detiene si detecta una instalación previa o claves
`move-to-workspace-1…10` personalizadas que Space Bar 34 restablecería.
El sensor de temperatura configurado corresponde a `coretemp` (paquete 0).

La reversión restaura los ajustes de ambas extensiones y retira solo las
instalaciones registradas por B3.2. Conserva las demás entradas de las listas
de extensiones y archiva el respaldo de B3.2 junto al de B3.1. La prueba
`bash ~/.dotfiles/tests/gnome-desktop-extensions.sh` descarga los ZIP y usa
un GNOME Shell Wayland aislado, con pantalla virtual y dconf temporal.

#### Panel flotante (B3.3)

```bash
~/.dotfiles/bin/dotfiles-desktop apply panel
~/.dotfiles/bin/dotfiles-desktop verify panel
~/.dotfiles/bin/dotfiles-desktop revert panel
```

B3.3 requiere B3.1 aplicado y Space Bar y Vitals activos. El manifiesto
fija el ZIP oficial de Open Bar 49 y el SHA-256 del parche local. La
instalación verifica ambos archivos antes de adaptar el ZIP extraído.
El parche iguala los márgenes laterales al superior, aplica el acento
visual a Space Bar y mantiene la tipografía heredada. Con el perfil
`openbar.toml`, Open Bar tampoco escribe archivos GTK ni usa los colores
del fondo de pantalla. El respaldo de B3.3 queda en `panel-active`.

La primera instalación devuelve `2` hasta que GNOME descubre la extensión
en un nuevo inicio de sesión. La reversión retira Open Bar y recupera sus
ajustes mediante el respaldo de B3.3. La prueba
`bash ~/.dotfiles/tests/gnome-desktop-panel.sh` usa un compositor Wayland
aislado para verificar el panel, el área de trabajo y la reversión.

#### Tiling híbrido (B4.1)

```bash
~/.dotfiles/bin/dotfiles-desktop apply tiling
~/.dotfiles/bin/dotfiles-desktop verify tiling
~/.dotfiles/bin/dotfiles-desktop revert tiling
```

B4.1 usa Forge 89 con B3.1–B3.3. Verifica el ZIP antes de aplicar el
parche local y registra los dos hashes en el manifiesto. El parche configura
el borde, descarga su CSS al revertir y sincroniza las reglas de flotación
que aplica Forge al alternar una ventana. También evita que un
transitorio o una ventana aún sin geometría dispare una división.
El perfil activa el tiling en los cuatro espacios y usa los 8 px de
margen que resultan de aplicar 4 px al monitor y 4 px a cada ventana.
Forge mantiene flotantes los diálogos, transitorios y ventanas
auxiliares que excluye de su árbol.

Los atajos provisionales son `Super+Alt+H/J/K/L` para enfocar,
`Super+Alt+F` para alternar una ventana y `Super+Alt+Ctrl+H/J/K/L`
para ampliar por borde. Con `Mayús`, el redimensionamiento se invierte.
Las demás combinaciones de Forge se dejan vacías hasta B4.2.
La auditoría cubre las asignaciones de GNOME, Mutter y Ubuntu Dock
y los atajos personalizados registrados por GNOME.

La instalación desactiva Ubuntu Tiling Assistant y conserva el estado
previo en `tiling-active`. La primera carga requiere un nuevo inicio de
sesión. `revert tiling` retira Forge, archiva su configuración de usuario
y devuelve Ubuntu Tiling Assistant a su estado anterior. Si hay un perfil
Forge previo en `$XDG_CONFIG_HOME/forge`, se conserva y se detiene la
instalación. La prueba `bash ~/.dotfiles/tests/gnome-desktop-tiling.sh`
usa un GNOME Wayland aislado y GTKWave. KLayout se comprueba sobre
XWayland en una sesión Wayland normal, con sus servicios de X11 activos.

#### Dock flotante (B3.4)

```bash
~/.dotfiles/bin/dotfiles-desktop apply dock
~/.dotfiles/bin/dotfiles-desktop verify dock
~/.dotfiles/bin/dotfiles-desktop revert dock
```

Open Bar carga la hoja de estilos del dock centrado, con iconos de 40 px,
8 px de margen inferior y esquinas de 12 px. Ubuntu Dock aparece al
mantener el puntero en el borde inferior y se oculta al retirarlo.
El dock oculto libera el área de trabajo y queda oculto en pantalla
completa. Las preferencias y la hoja de estilos tienen respaldo propio.

#### Atajos GUTS (B4.2)

El [estándar de atajos](docs/KEYBINDINGS.md) explica la semántica, las
asignaciones y la reversión del perfil `keybindings`. Los dos perfiles
tienen respaldos independientes. El test `tests/gnome-desktop-gks.sh`
usa GNOME Wayland aislado para medir el dock y comprobar la reversión.
`tests/gks-apps.sh` revisa los atajos de las aplicaciones.

Kitty se instala desde el archivo oficial fijado por SHA-256, no mediante
un script remoto. Su lanzador gestionado respeta XDG_DATA_HOME y usa los
respaldos de C3; no modifica preferencias GNOME. Ver [artefactos](setup/ARTIFACTS.md).

Al pasar desde una revision anterior a C2, obten primero el codigo nuevo
en el clon de Git. La revision antigua conserva su propio comportamiento;
en particular, su preflight podria exigir GSettings antes de actualizar.
No ejecutes el instalador antiguo para recuperar esta separacion.

`--with-avr` instala `gcc-avr`, `binutils-avr`, `avr-libc`, `avrdude` y `make`.
La selección se conserva en `install` y `update`; el estado anterior se adapta
automáticamente. `doctor` revisa las herramientas y el encabezado `avr/io.h`.

### Firmware AVR desde Neovim

Abre un archivo C del proyecto. Neovim encuentra el Makefile más cercano, tanto
en la raíz como en `C0DE/`. Detecta AVR si usa `avr-gcc` o `avr-g++`; también puedes
seleccionar el destino con `Espacio rt` y guardarlo en `.nvim/cpp.json`.
En `Inversor-Trifasico-SPWM`, la raíz del firmware es `C0DE/`: allí quedan
`Makefile`, `compile_commands.json` y `.nvim/cpp.json`. Desde terminal usa
`make -C C0DE` si estás en la raíz del repositorio.

| Atajo | Acción |
|---|---|
| `Espacio rp` | Panel del proyecto y herramientas disponibles |
| `Espacio rg` | Generar `compile_commands.json` con Bear para `gd` |
| `Espacio rc` | Compilar con el Makefile |
| `Espacio rm` | Escribir un objetivo: `size`, `disasm`, `clean` o `flash` |
| `Espacio rl` | Ver la salida en vivo |

Para indexar, deja vacío el objetivo de `rg` o elige uno que solo compile.
clangd consulta el compilador AVR instalado para localizar sus encabezados y
usa los flags reales del proyecto, incluidos `-mmcu`, `-I` y `-DF_CPU`.
Los objetivos deben existir en tu Makefile. AVR se reconoce como firmware y
`Espacio re` no lo ejecuta en la PC. La grabación requiere elegir `flash`
manualmente y configurar el programador en el proyecto. El instalador no graba
memorias ni cambia fusibles; `F_CPU` y la frecuencia del reloj se definen en cada proyecto.

### Servidores opcionales

Apache y OpenSSH son opcionales e independientes. Se instalan mediante APT y
su selección se conserva para los siguientes `install` y `update`; omitir una
opción después no desinstala el componente. El estado anterior se adapta
automáticamente, sin volver a usar `--migrate-state`.

APT puede activar estos servicios al instalarlos. Según su configuración, pueden
aceptar conexiones de red (puertos predeterminados: HTTP 80 y SSH 22). Los módulos
conservan tus sitios, permisos de `/var/www`, autenticación y claves existentes,
y dejan las reglas del firewall bajo tu control. `doctor` comprueba que estén
disponibles los ejecutables seleccionados; no prueba una conexión de red.

### Si ya usabas el repositorio anterior

Este repositorio empieza con un historial Git nuevo. El estado de una instalación
anterior puede impedir `install` porque su commit ya no existe aquí. En el clon
del nuevo repositorio, ejecuta una sola vez:

```bash
bash bin/dotfiles install --migrate-state
```

La opción respalda el estado anterior en
`${XDG_STATE_HOME:-~/.local/state}/dotfiles/install.state.backup.XXXXXX` y conserva
los componentes opcionales seleccionados. El nuevo commit solo queda
registrado como aplicado al terminar. Si falla, corrige el error y repite `install`.
`update` mantiene la protección frente a revisiones antiguas; la migración nunca
se hace automáticamente. El repositorio debe estar sin cambios locales.

### Migración desde v1.0.0 en ~/.dotfiles

Sigue el [procedimiento de migración de Core](setup/CORE_INSTALLATION_RELEASE.md)
para esta entrega; no ejecutar extensiones físicas diferidas.

En Workstation la instalación definitiva utiliza exclusivamente el
repositorio existente `~/.dotfiles`; los scripts siguen siendo portables.
No clones encima, crees otro entorno permanente, borres ni renombres
la instalación activa.
Antes de actualizar, respalda datos y configuraciones personales fuera del
repositorio, inspecciona `git status --short --branch`, `git remote -v` y
el commit instalado; exige árbol limpio y origen correcto.

Se comprobó que el tag publicado `v1.0.0` apunta al commit
`5549df1c51ae9f38a702b5b82e97d9e4306ab939`, ancestro de dev.
Las cinco versiones C4 objetivo coinciden con esa revisión. En una
migración futura, después de revisar los cambios, avanza el clon limpio
por Git a la revisión aprobada de dev, sin reescribir el tag ni main.
Si ya estás en dev, haz fetch de origin/dev y fast-forward únicamente;
si estás en el tag o main, selecciona localmente dev de forma explícita
con el árbol limpio (no ejecutes el updater antiguo contra main).
Desde la revisión nueva ejecuta `bash bin/dotfiles plan`; si no detecta
bloqueos y autorizas aplicar, `bash bin/dotfiles install`. No se espera
necesitar `--migrate-state` para un estado válido de ese tag.
Los enlaces antiguos compatibles se conservan sin reclamar propiedad,
y los artefactos compatibles por versión tampoco se convierten en
recibos C4 inventados. Revisa repositorios Zsh y colisiones de destinos.

Si hay divergencia real, otros cambios locales o el preflight indica
conflicto, detente: conserva el directorio y sus respaldos. Resuelve el
conflicto en el repositorio existente de forma explícita; no crees un clon
hermano como solución ni uses `--migrate-state` para eludirlo.
OpenROAD/OpenSTA, el flujo físico y la Línea B se incorporarán más tarde
a la misma instalación mediante revisiones autorizadas, sin reinstalar
Core ni mantener otra instancia.

No traslades automáticamente ninguno de los árboles: los enlaces y
registros anteriores pueden contener destinos absolutos; una futura
reubicación exige revisión de esos enlaces y del índice. No se ha realizado
esta migración sobre el equipo del usuario.

[Bases y decisiones del entorno de desarrollo](setup/DEVELOPMENT.md).


### Estado compartido entre ramas

Se admiten los formatos de estado 1 a 4. La selección `stm32` del formato 4
se conserva al instalar o actualizar desde `main`, para seguir utilizándola
en la rama de integración STM32.

Si una versión anterior muestra `Versión de estado no soportada`, descarga
primero la corrección con Git, porque `dotfiles update` lee el estado antes
de sincronizar el repositorio. Desde `main`:

```bash
git pull --ff-only
bash bin/dotfiles install --migrate-state
```

La migración respalda el estado cuando la revisión aplicada pertenece a una
rama divergente o a otro historial y conserva los componentes opcionales.
`dotfiles check` incluye pruebas de lectura, escritura y migración del estado.

## Comandos

| Comando | Uso |
|---|---|
| `dotfiles help` | Ver comandos y opciones |
| `dotfiles plan [opciones]` | Planificar install sin efectos persistentes |
| `dotfiles update` | Actualizar el repositorio y sus componentes |
| `dotfiles doctor` | Revisar enlaces y herramientas instaladas |
| `dotfiles check` | Comprobar sintaxis y regresiones aisladas |
| `dotfiles check --nvim` | Validar plugins, parsers, LSP, formato, atajos y terminal con las herramientas instaladas |
| `dotfiles link` | Aplicar los enlaces de configuración |
| `dotfiles backups [id]` | Consultar el indice o un respaldo de C3 |
| `dotfiles restore <id> [--dry-run]` | Recuperar un objeto o inspeccionar sin escribir |

### Diagnóstico y mantenimiento de Neovim

`:DotfilesHealth` muestra versiones, herramientas, parsers y errores de carga;
`:ConformInfo` revisa los formateadores y `Espacio ci` muestra el estado LSP.
Si falla una herramienta o parser, el editor conserva la edición básica y avisa.
`dotfiles doctor` sigue considerando incompleto un componente obligatorio.
Para reparar la instalación, ejecuta `dotfiles install`.

El núcleo prepara parsers de C, C++, Lua, Bash, SystemVerilog (también para
Verilog), VHDL y Python. Los demás son opcionales: `:TSInstall gitcommit`, por
ejemplo, usa las revisiones del plugin fijado. Un fallo de `gitcommit` no bloquea
el editor ni una instalación del núcleo. Los parsers auxiliares ya instalados se
conservan y se reconcilian durante la preparación.

C/C++ y Python disponen de LSP, autocompletado, formato y DAP. Verilog/SV y VHDL
disponen de LSP, autocompletado, parsers y acciones de simulación. El formato de
Verilog/SV sigue siendo manual con `Espacio cf`. VHDL usa VSG al guardar y con
`Espacio cf`; `:FormatToggle` permite alternar el formato al guardar.
La depuración de HDL se realiza con simulación y ondas.

VSG 3.35.0 se incorpora al módulo HDL mediante Mason en `dotfiles install` o
`dotfiles update`. El perfil predeterminado de `config/nvim/.vsg.json` aplica
sangría de dos espacios y conserva mayúsculas, nombres y saltos de línea.
Para personalizarlo, copia ese archivo como `.vsg.json` o `vsg.json` en tu
proyecto y ajusta las reglas. Se elige el archivo más cercano al código y
sustituye el perfil predeterminado. Esta integración utiliza configuraciones
JSON de reglas, sin `file_list` ni `file_rules`, para formatear solo el buffer
actual. `:ConformInfo` muestra el estado de `vsg`; `:DotfilesHealth` y
`dotfiles doctor` revisan la herramienta instalada.

La instalación y el funcionamiento de esta incorporación de VSG están
pendientes de pruebas.

Los detalles de versiones y validación están en [setup/README.md](setup/README.md).

### Grafo de Git desde la terminal

Serie forma parte de la instalación predeterminada y de `dotfiles update`.
Se descarga el binario oficial para Linux x86_64 o ARM64, se comprueban su
SHA-256 y versión, y se expone en `~/.local/bin/serie`. Las versiones se
declaran en `setup/versions.sh`, la integridad en `setup/artifacts.conf`;
`dotfiles doctor` comprueba Serie. Ver [artefactos](setup/ARTIFACTS.md).

Dentro de un repositorio Git, ejecuta:

```zsh
glpick
```

| Tecla | Acción |
|---|---|
| `↑` / `↓` o `j` / `k` | Recorrer los commits |
| `Enter` | Consultar el detalle del commit |
| `Tab` | Abrir la lista de referencias |
| `/` | Buscar |
| `q` | Regresar a la terminal |

`glpick` acepta opciones de Serie, por ejemplo `glpick --max-count 500`.
El grafo usa el protocolo gráfico de la terminal; ejecútalo en Kitty u otra
[terminal compatible](https://lusingander.github.io/serie/getting-started/compatibility.html).

### Aplicaciones STM32 desde Zsh

| Comando | Acción |
|---|---|
| `cubeide` | Abrir STM32CubeIDE como usuario normal |
| `cubeprog` | Abrir STM32CubeProgrammer con `sudo` |

Las aplicaciones deben estar instaladas. `cubeide` busca `stm32cubeide` en el
`PATH`, en `/opt/st/stm32cubeide*/` y en `~/st/stm32cubeide*/`.
`cubeprog` utiliza
`~/STMicroelectronics/STM32Cube/STM32CubeProgrammer/bin/STM32CubeProgrammer`.
Ambos conservan la salida en la terminal y aceptan argumentos adicionales.

Si tu instalación está en otra ubicación, puedes indicar el ejecutable completo:

```zsh
STM32_CUBEIDE_GUI="/ruta/STM32CubeIDE/stm32cubeide" cubeide
STM32_PROGRAMMER_GUI="/ruta/STM32CubeProgrammer/bin/STM32CubeProgrammer" cubeprog
```

## Organización

- `config/`: archivos de Zsh, Kitty, Neovim y Ruff.
- `setup/`: módulos de instalación y versiones de herramientas.
- `bin/`: comandos `dotfiles`, `check` y `doctor`.
- `lib/`: funciones compartidas por el instalador.

