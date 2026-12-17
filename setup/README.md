# Núcleo y mantenimiento de Dotfiles

La terminal se orienta al desarrollo HDL y conserva Python y C/C++ dentro del
núcleo. Este documento registra la reorganización del instalador y el
fortalecimiento de Neovim, manteniendo las responsabilidades existentes.

## Fase 1: base protegida

- [x] Continuar `refactor/dotfiles-core`, creada desde `main`, conservando sus commits previos de GNOME y pruebas.
- [x] Documentar el núcleo, la integración por entorno y los módulos opcionales.
- [x] Conservar `config/`, `bin/`, `lib/` y `setup/` como estructura principal.
- [x] Revisar duplicaciones y dependencias antes de mover o eliminar archivos.
- [x] Mantener `feature/stm32-dfu` independiente durante la reorganización.

La revisión parte de `a629c90` en `refactor/dotfiles-core`, que contiene los
ocho commits posteriores a `main` (`9bb6e79`). La integración STM32 permanece
en `feature/stm32-dfu` (`abdc2ba`); esta fase no incorpora su código. El campo
`stm32` del estado persistente sigue conservándose entre ramas.

## Responsabilidades

| Ubicación | Responsabilidad |
|---|---|
| `config/` | Configuraciones de terminal, editor y herramientas |
| `bin/` | Interfaz `dotfiles` y comandos de comprobación |
| `lib/` | Funciones compartidas, enlaces, estado y sincronización |
| `lib/common.sh` | Utilidades generales y wrappers historicos de paquetes |
| `lib/packages.sh` | Fachada de paquetes y validacion del backend |
| `lib/packages/apt.sh` | Consulta dpkg, instalacion APT y marcadores por ejecucion |
| `lib/packages/pacman.sh` | Consulta dependencias locales e instala faltantes sin refrescar la BD |
| `setup/packages/arch.conf` | Paquetes, comandos y disponibilidad Arch; sin duplicar el grafo |
| `setup/` | Instaladores, versiones y preparación de Neovim |

`tests/` contiene las comprobaciones auxiliares. Esta fase añade pruebas de
protección de enlaces y respaldos sin mover las responsabilidades anteriores.

## Inventario de módulos

Typst se instala con Core mediante los módulos `typst`, `tinymist` y `websocat`.
`nvim-tools` restaura el plugin de vista previa y el parser fijados.
[Guía de Typst](../docs/NEOVIM-N4.md)

El manifiesto único de módulos es `setup/modules.conf`. Cada línea declara
nombre, selección (`core`, `optional`, `gnome` reservado para Desktop,
`deferred` para capacidades Core temporalmente diferidas y `experimental`
para infraestructura no seleccionada),
dependencias, comandos de
`doctor` y paquetes APT, separados por `|`. Se lee como datos, sin `source`
ni `eval`. Los instaladores consumen sus paquetes con `apt_install_module`.

Ese nombre se conserva como wrapper de `dotfiles_packages_install_module`.
La interfaz comun, las reglas APT/Pacman y sus pruebas se describen en
[Gestion de paquetes](PACKAGES.md). El manifiesto principal conserva sus
datos APT y Arch declara sus diferencias en `setup/packages/arch.conf`.
Core en Arch sigue bloqueado por GHDL obligatorio sin proveedor aprobado y
validado. El inventario siguiente describe la ruta Ubuntu/Debian existente;
la matriz Arch y sus limitaciones estan en la documentacion de paquetes.

Las dependencias deben aparecer antes que sus consumidores y estar activas.
El orden explícito evita ciclos y mantiene `nvim-tools` al final, después de
instalar también los opcionales seleccionados. `lib/modules.sh` valida el
manifiesto y comparte la seleccion entre `plan`, el instalador y `doctor`.
`setup/manifest.sh` sigue declarando los enlaces, una responsabilidad distinta.

| Selección | Módulos | Responsabilidad y dependencias |
|---|---|---|
| Núcleo | `base` | Descargas, búsqueda, Python 3, portapapeles, fuentes y ShellCheck mediante APT |
| Núcleo | `git`, `serie` | Git/GitHub CLI y grafo interactivo; Serie se instala desde su binario oficial con SHA-256 |
| Núcleo | `zsh` | Zsh, fzf, Oh My Zsh y plugins obtenidos mediante Git |
| Núcleo | `kitty`, `fonts` | Terminal e Iosevka Nerd Font; utilizan las dependencias de descarga de `base` |
| Núcleo | `tmux`, `btop` | Paquetes nativos; configuración y tema Mocha |
| Núcleo | `fastfetch`, `vscode`, `zen` | Artefactos fijados y activadores C4; Code y Zen requieren bibliotecas nativas |
| Núcleo | `nvim` | Ejecutable local de Neovim con versión administrada |
| Núcleo | `cpp` | Compiladores, construcción, índice con Bear, clangd, formato y GDB mediante APT |
| Núcleo | `python` | Python/venv y Node/npm, requeridos para el entorno Python y Pyright |
| Núcleo | `hdl` | GHDL, GTKWave e Icarus Verilog mediante APT |
| Núcleo | `oss-cad` | Verilator, formal, síntesis y frontends Slang/GHDL; único proveedor aislado |
| Núcleo | `pdk-gf180`, `pdk-sky130` | Assets Ciel fijados, verificados y activados por familia |
| Diferido | `openroad`, `vlsi-signoff` | Gates físicos activos; no se ejecutan sus instaladores desde Core |
| Experimental | `orfs` | Fuente fijada, no seleccionada ni retirada automáticamente |
| Núcleo | `klayout-python`, `physical-verification` | Wheel fijado y verificadores nativos (sin certificar signoff) |
| Núcleo | `treesitter-cli` | CLI de Tree-sitter; utiliza descarga y extracción preparadas por `base` |
| Núcleo | `nvim-tools` | Restaura plugins, instala herramientas Mason y compila parsers después de preparar Neovim, C/C++, Python, HDL y Tree-sitter CLI |
| Desktop (reservado) | `gnome` | Fuera de Core; dependencias declaradas Kitty/Python, perfil no implementado |
| `--with-avr` | `avr` | GCC/Binutils AVR, AVR-LibC, AVRDUDE y Make |
| `--with-riscv` | `riscv` | GCC/Binutils bare-metal, GDB multiarch y QEMU mediante APT |
| `--with-docker` | `docker` | Docker Engine, Buildx y Compose desde el repositorio oficial |
| `--with-apache` | `apache` | Servidor Apache mediante APT |
| `--with-ssh` | `ssh` | Servidor OpenSSH mediante APT |

`nvim-tools` obtiene la lista de herramientas de
`config/nvim/lua/config/nvim/tools.lua`: Lua LS, StyLua, shfmt, Verible,
VHDL LS, VSG, CodeLLDB, Pyright, Ruff y debugpy. Los parsers se declaran en
`config/nvim/lua/config/nvim/parsers.lua`. Cada paquete Mason identifica el
módulo al que pertenece: Neovim, C/C++, HDL o Python. El instalador comunica
la selección a Neovim; fuera del instalador, las herramientas toman los módulos
del núcleo del mismo manifiesto. Clangd, clang-format y ShellCheck proceden de
APT. Las versiones de herramientas y plugins mantienen sus archivos existentes.

Consulta [Digital VLSI](VLSI.md) para los locks, pruebas y gates obligatorios.
Los gates físicos pendientes no bloquean Core; sí rechazan las operaciones
físicas no validadas. `plan`, `install`, `update` y `doctor` distinguen
capacidades diferidas y ORFS experimental. Los restantes bloqueos, incluidos
GHDL en Arch y las ABI, se mantienen. Ver la [entrega Core](CORE_INSTALLATION_RELEASE.md).

Python 3 tambien ejecuta la serializacion de perfiles
de C/C++ y HDL desde Neovim. Node/npm ejecutan e instalan Pyright. No se
consideran dependencias prescindibles por tener instalados otros intérpretes.

El modo `riscv.sh --source` sigue siendo una operación manual distinta del
flag público `--with-riscv`. Las funciones Zsh para KiCad, ISE y STM32 abren
aplicaciones instaladas por separado; su presencia no implica que pertenezcan
al núcleo ni que el instalador deba descargarlas.

## Duplicaciones y dependencias revisadas

| Hallazgo | Evidencia | Decisión en esta fase |
|---|---|---|
| Paquetes APT repetidos | Git y fzf son requisitos de varios módulos; Python/venv también | Sus declaraciones están centralizadas en `modules.conf`. `apt_install` comprueba los instalados y registra los paquetes ya procesados durante cada ejecución para evitar trabajo repetido en `update` |
| Posibles dependencias sobrantes | `wget` y el ejecutable `jq` no tienen llamadas directas identificadas en los scripts actuales; `gh --jq` es una opción de GitHub CLI | Registrar candidatos y revisar instaladores externos antes de eliminarlos |
| Comprobación local de archivos | `has` en `cpp.lua` y `project.lua` realiza la misma consulta breve | Mantener los helpers locales; extraerlos por sí solos añadiría otra dependencia entre módulos |
| Serialización de perfiles | `cpp.store` y `tasks.store_profile` utilizan `python3 -m json.tool` | Mantener las escrituras separadas: C/C++ guarda un perfil propio y HDL combina perfiles. La coincidencia de la llamada a json.tool no justifica otra abstracción |
| Código Verilog/VHDL parecido | Ambos usan `tasks.project_root`, perfiles, archivos, procesos y testbenches | La infraestructura común ya se comparte. Mantener separados los índices y comandos de cada lenguaje |
| Validación de comandos | `require_command` en Bash y `dotfiles_need` en Zsh | Conservar separados: los instaladores terminan ante un fallo; el shell interactivo debe devolver el control al usuario |

La revisión no identifica todavía una eliminación segura de dependencias.
No se eliminan paquetes, archivos ni interfaces públicas por similitud visual.

## Comprobaciones y alcance

Ejecutar desde la raíz del repositorio:

```bash
bash bin/dotfiles check
```

El comando comprueba sintaxis Bash/Zsh y ejecuta las regresiones de estado,
CLI, GNOME, enlaces e instalación. Las pruebas de enlaces usan una copia temporal de los
archivos gestionados y un directorio de usuario aislado. Cubren respaldos de
archivos, directorios y enlaces rotos, rutas con espacios, un `XDG_CONFIG_HOME`
externo al directorio de usuario, dos ejecuciones consecutivas, destinos
protegidos, orígenes ausentes y recuperación si falla la creación de un enlace.
Las preferencias reales de GNOME no se modifican.

La revisión inicial de la fase 1 no tenía ShellCheck ni Neovim disponibles.
Las comprobaciones reales añadidas en la fase 3 se describen a continuación;
las simulaciones de instalación no equivalen a instalar todo el sistema.

## Fase 2: instalación compartida y repetible

- [x] Compartir módulos, dependencias, paquetes APT y comandos de diagnóstico mediante `setup/modules.conf`.
- [x] Conservar HDL y Python en el núcleo y todos los flags existentes; no añadir `--with-hdl` ni `--with-python`.
- [x] Seleccionar las herramientas Mason según el módulo al que pertenecen.
- [x] Mantener el formato de estado 4 y la lectura de los formatos 1–4, incluida la selección STM32.
- [x] Comprobar en `doctor` los componentes seleccionados; la integracion GNOME automatica de esta fase se retiro en C2.
- [x] Evitar paquetes APT repetidos, restauraciones de plugins completos y descargas redundantes de la clave de Docker.

`install` conserva los paquetes disponibles. `update` reconcilia las versiones
previstas para los componentes seleccionados, sin actualizar todo el sistema.
El registro APT y sus archivos temporales duran una sola ejecución; no se usa
una caché persistente para decidir que una instalación está completa.

La preparación de Neovim comienza con una comprobación local en modo de solo
lectura. Si está completo, termina sin restaurar plugins ni instalar herramientas.
Si solo faltan herramientas o parsers, conserva los plugins verificados. Los
errores persistentes siguen impidiendo marcar la instalación como terminada.

`tests/install.py` prueba diez casos con Git local y sustitutos aislados: núcleo,
opciones persistentes, estados antiguos, recuperación, actualización por avance
rápido, validación del manifiesto, selección de `doctor`, APT y preparación de
Neovim/Docker. No usa red ni servicios reales. `tests/tools.lua` comprueba
selección, idempotencia y reconciliación de Mason con un registro simulado;
`check` lo ejecuta cuando Neovim está disponible.

## Fase 3: Neovim predecible y recuperable

- [x] Cargar LSP, acciones y snippets de HDL solo cuando corresponde al lenguaje.
- [x] Reservar las descargas a la preparación explícita y fijar también las restricciones de Lazy.
- [x] Separar siete parsers esenciales de los auxiliares, incluido `gitcommit`.
- [x] Verificar commits de plugins, marcadores de descargas incompletas, herramientas y revisiones de parsers.
- [x] Mantener edición y guardado con diagnóstico visible ante componentes ausentes o dañados.
- [x] Ajustar `.clang-format` al estándar y conservar las reglas del proyecto.
- [x] Incorporar VSG al núcleo HDL, con versión fijada y perfil de sangría para VHDL.
- [ ] Ejecutar las pruebas de instalación y formato de VSG; se posponen por acuerdo.
- [x] Validar carga, LSP, formato, atajos, terminal y DAP Python; dejar una prueba ejecutable de CodeLLDB para un host con permiso de depuración.

### Versiones y actualización controlada

| Componente | Fuente de versión | Conjunto de referencia |
|---|---|---|
| Neovim | `setup/versions.sh` | 0.12.5; mínimo 0.12.0 |
| Plugins, incluidos Lazy y Tree-sitter | `config/nvim/lazy-lock.json` | 40 commits exactos; restricciones `commit` y `pin` en la configuración |
| Tree-sitter CLI | `setup/versions.sh` | 0.27.0 |
| Parsers | Registro del commit fijado de `nvim-treesitter` | Revisiones exactas de C, C++, Lua, Bash, SystemVerilog, VHDL y Python |
| Lua LS / StyLua / shfmt | `config/nvim/lua/config/nvim/tools.lua` | 3.19.1 / v2.5.2 / v3.14.1 |
| Verible / VHDL LS | Mismo catálogo Mason | v0.0-4296-g0f262651 / v0.88.0 |
| VSG, formato VHDL | Mismo catálogo Mason | 3.35.0; incorporación pendiente de pruebas |
| CodeLLDB / Pyright / Ruff / debugpy | Mismo catálogo Mason | v1.12.3 / 1.1.414 / 0.16.10 / 1.8.22 |
| clangd / clang-format | APT de la distribución | 18.1.3 usado en las pruebas; no se duplica su instalación en Mason |

Los commits del lockfile se aplican también a los specs de Lazy: `:Lazy update`
no adelanta los plugins fijados. El instalador usa una copia del lockfile para
que la preparación no reescriba las versiones del repositorio. Para cambiar
versiones se edita deliberadamente la fuente correspondiente, se valida el
conjunto y se registra en Git. Las herramientas externas se aceptan, pero
`doctor` advierte que su versión no está verificada por Mason. Una versión
Mason diferente se conserva durante `install` y se reconcilia con `update`.

La revisión de parsers compara el binario cargable y el recibo de revisión con
el registro fijado. No instala auxiliares nuevos automáticamente. Un auxiliar
existente se conserva; si falla su reconciliación se informa como advertencia.
La edición de commits sigue funcionando sin el parser `gitcommit`.

### Formato de VHDL

El paquete Mason `vhdl-style-guide` proporciona `vsg`, asociado al módulo
`hdl`. El catálogo compartido lo incluye en la instalación y el diagnóstico;
abrir Neovim no lo descarga. Conform utiliza su adaptador VSG existente, sin
añadir plugins ni cambiar el lockfile.

El respaldo `config/nvim/.vsg.json` habilita únicamente las reglas de sangría,
con dos espacios. Conserva la capitalización y la distribución de firmas
y llamadas, sin imponer cortes por longitud. Se aplica al guardar mientras
el formato automático esté activo, o con `Espacio cf` de forma explícita.

La búsqueda ascendente desde el archivo editado admite `.vsg.json` y
`vsg.json`. El archivo más cercano sustituye el respaldo; para personalizarlo,
conviene copiar el perfil del repositorio y modificar sus reglas. Las
configuraciones YAML y las rutas globales de VSG no se buscan desde esta
integración. Si el JSON es inválido o contiene `file_list` o `file_rules`,
se omite el formato y se muestra el motivo en `:DotfilesHealth`.

VSG 3.35.0 necesita un archivo para `--fix`; `--stdin` solo sirve para revisión.
Conform escribe una copia temporal, ejecuta VSG con un solo proceso y aplica
el resultado al buffer cuando termina sin errores. La configuración de
Neovim excluye las listas de archivos para que VSG no amplíe la operación a
otros archivos del proyecto. Las rutas relativas de reglas locales se
resuelven desde el directorio de la configuración elegida.

Referencias de implementación: [registro Mason](https://github.com/mason-org/mason-registry/blob/main/packages/vhdl-style-guide/package.yaml),
[VSG 3.35.0](https://github.com/jeremiah-c-leary/vhdl-style-guide/tree/3.35.0) y
[adaptador Conform fijado](https://github.com/stevearc/conform.nvim/blob/016802de402556da54c36bd7359b441266b01cdd/lua/conform/formatters/vsg.lua).

### Validación del editor

```bash
dotfiles check
dotfiles doctor
dotfiles check --nvim
# En un host que permita ejecutar depuradores:
DOTFILES_TEST_DAP=1 dotfiles check --nvim
```

`tests/nvim.py` usa Neovim real en directorios de usuario temporales, sin plugins
ni red: comprueba apertura/guardado, diagnóstico, fallo de descarga, modo de
solo lectura, parsers ausentes o incompatibles, marcadores de instalación y
preservación del formato si falla el ajuste de casos. Cuando está disponible,
clang-format comprueba también llaves, sangría y firmas/llamadas largas.

`tests/nvim-runtime.lua` usa los plugins y herramientas de la instalación
enlazada con proyectos temporales. Comprueba los parsers esenciales, conexiones
LSP por lenguaje, navegación C, capacidades de autocompletado, formato C/C++,
prioridad de `.clang-format`, Ruff, StyLua, Verible, VSG, atajos y entrada/salida de terminal.
La prueba DAP opcional compila un programa C y lo ejecuta con CodeLLDB; también
inicia Python con debugpy, comprueba una pausa y continúa hasta terminar.
Se puede seleccionar un adaptador con `DOTFILES_TEST_DAP=c` o
`DOTFILES_TEST_DAP=python`.

Antes de agregar VSG, la revisión `c9d1129` se probó en Ubuntu 24.04 x86_64 con Neovim 0.12.5, los 40
plugins del lockfile, las nueve herramientas Mason y los siete parsers. Pasaron
`dotfiles check --nvim` y la variante `DOTFILES_TEST_DAP=python`: incluye
conexiones LSP para C/C++, Python, Verilog/SV, VHDL y Lua, navegación y respuesta
de autocompletado C, formato y terminal. La preparación repetida terminó sin
descargas y sin cambios en el lockfile, los recibos Mason ni los parsers.

La incorporación de VSG eleva el catálogo a diez herramientas Mason. Se
actualizaron las comprobaciones existentes para incluir su selección, versión
y sangría en VHDL, pero no se ejecutaron. Quedan pendientes su instalación,
repetición, formato manual y al guardar, prioridad del perfil del proyecto y
recuperación ante errores de configuración o de sintaxis VHDL.

CodeLLDB inició, pero el sistema rechazó el lanzamiento del programa con
`ptrace failed: Operation not permitted`. Su ejecución queda pendiente en
un host con ese permiso. No se validaron la alternativa GDB, hardware ni la
interfaz gráfica de GTKWave; forman parte de las comprobaciones posteriores.

C/C++ conserva formato al guardar. Lua usa dos espacios y evita cortes por
longitud con el respaldo `.stylua.toml`; la configuración del proyecto tiene
prioridad. Verilog/SV mantiene formato manual; VHDL tiene VSG configurado para
formato al guardar y explícito. Los fallos opcionales no bloquean la edición;
los componentes obligatorios incompletos sí hacen fallar `doctor` y el instalador.

## Siguientes fases

La fase 4 completará la matriz de instalaciones limpias, combinaciones de
opcionales, migración del estado y recuperación. La fase 5 cubrirá limpieza,
documentación final y la fusión a `main` después de superar las pruebas.
