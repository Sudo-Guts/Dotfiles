# GUTS Dotfiles

Entorno de desarrollo para Ubuntu 24.04 LTS. Core incluye Zsh, Git y GitHub
CLI, Kitty, Btop, Serie, VS Code, Zen, Neovim, Typst y herramientas C/C++,
Python, HDL y EDA. RISC-V es el único módulo opcional. GNOME tiene su
propio instalador de perfiles.

## Instalar y actualizar

```bash
git clone --branch dev https://github.com/Sudo-Guts/Dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./bin/dotfiles plan
./bin/dotfiles install
dotfiles doctor
```

`plan` es de solo lectura. `install` conserva los paquetes disponibles, usa
APT para los requisitos nativos y crea enlaces para las configuraciones.
`dotfiles install --with-riscv` añade GCC y Binutils bare-metal, GDB
multiarch y QEMU. La selección persiste. `install --change-shell` cambia
el shell predeterminado a Zsh cuando se solicita explícitamente.
Si ya tienes un clon en `~/.dotfiles`, conserva ese directorio y sus
respaldos. Revisa `git status --short --branch` y `git remote -v`
antes de avanzar a `dev`. Ante cambios locales, divergencia o conflictos
de propiedad en `plan`, resuélvelos antes de instalar.

`dotfiles update` valida el candidato, avanza la rama por fast-forward y
aplica la revisión. Requiere un árbol limpio. Al saltar desde una versión
cuyo actualizador todavía exige los archivos de Pacman retirados, verifica
que el árbol esté limpio, ejecuta `git fetch origin`, avanza con
`git merge --ff-only origin/dev` y ejecuta `dotfiles install` en Noble.

`dotfiles link` aplica únicamente enlaces gestionados. `dotfiles check`
comprueba estáticamente Bash, Zsh, Python, TOML, JSON y Lua con las
herramientas disponibles. `dotfiles check --nvim` exige Neovim para validar
Lua. `dotfiles doctor` verifica el estado instalado, los enlaces y los pines.

## Estado, integridad y recuperación

El estado reside en `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles`.
Los formatos 1–4 se leen como datos. Las selecciones históricas se conservan
y RISC-V sigue siendo la selección opcional vigente. Si cambias a un
historial que el estado no reconoce, `dotfiles install --migrate-state`
respalda el estado anterior en `install.state.backup.XXXXXX`, mantiene sus
selecciones y aplica la revisión. Un estado válido que apunta a un ancestro
del clon, incluido `v1.0.0`, se conserva con `dotfiles install`.

C3 registra los archivos sustituidos y su propiedad en un diario con
bloqueo. Los originales quedan en `<destino>.backup.XXXXXX/original`.
C4 verifica las descargas con tamaño y SHA-256, prepara un payload
versionado y conmuta sus enlaces mediante C3.

```bash
dotfiles backups
dotfiles backups 000000000001
dotfiles restore 000000000001 --dry-run
dotfiles restore 000000000001
```

Sustituye el ID por el del respaldo que quieras recuperar. La restauración
comprueba el destino y el respaldo. Ante cambios o archivos ajenos, conserva
los objetos e informa del conflicto. El historial de revisiones sirve para
diagnosticar instalaciones pendientes, y se reintenta con `install` o
`update`. La retirada de enlaces históricos de Tmux y Fastfetch usa los
recibos de C3. Los payloads antiguos de Fastfetch quedan archivados.

Para huellas antiguas ligadas a un dispositivo de almacenamiento, ejecuta
`dotfiles integrity-migrate --legacy-device N --dry-run` con el identificador
histórico verificado. Al quitar `--dry-run`, la migración conserva los
metadatos originales y convierte solo huellas demostrables. La opción
`--mark-applied` está reservada al historial A5.6 admitido por su verificador.

## GNOME y atajos

`~/.dotfiles/bin/dotfiles-desktop` funciona en Ubuntu GNOME Shell 46.
`apply`, `verify` y `revert` gestionan el perfil base. Los ámbitos
`extensions`, `panel`, `tiling`, `dock` y `keybindings` se aplican en ese
orden y cada uno tiene su propio respaldo. Revierte primero los perfiles
dependientes. Un código de salida 2 al instalar una extensión indica que
GNOME todavía debe cargarla en un inicio de sesión nuevo. El estado Desktop
se guarda en `${XDG_STATE_HOME:-$HOME/.local/state}/guts-desktop/gnome`.

En GNOME y Forge, Super+H/J/K/L enfoca, Super+Mayús mueve y Super+Ctrl
redimensiona. Super+1–4 selecciona un espacio. El cierre usa Super+Delete
física, que en la distribución configurada emite BackSpace. Los atajos se
declaran en [GNOME](config/gnome/keybindings/gnome.toml) y
[Forge](config/gnome/keybindings/forge.toml).

Kitty, Neovim y VS Code cargan sus atajos GKS desde sus propias
configuraciones. Kitty usa Ctrl+Mayús, Neovim usa Espacio y VS Code usa
Ctrl+Mayús+F12 como acorde. H/J/K/L enfocan, X/Y dividen y Enter crea una vista. Las
configuraciones detalladas están en [Kitty](config/kitty/keybindings.gks.conf)
y [VS Code](config/vscode/keybindings.json). `dotfiles link` gestiona el
archivo de atajos de VS Code con el mismo respaldo C3 usado para sus
preferencias. En Neovim, `vim.g.dotfiles_gks = false` antes de cargar
los atajos conserva las asignaciones alternativas.

## Neovim

El bootstrap verifica las revisiones de Lazy, las herramientas de Mason y
los parsers obligatorios. `dotfiles doctor` comprueba el perfil.
`:DotfilesHealth` y `:checkhealth` muestran el diagnóstico en el editor.

Los operadores HDL se mantienen en ASCII. Verible distingue los
diagnósticos de Verilog y SystemVerilog y GHDL y GTKWave siguen disponibles.
En Wayland, `y` y `yy` copian al sistema, `p` y `P` pegan del sistema y
los registros explícitos conservan su comportamiento. La sangría
predeterminada es de dos espacios. Las reglas del lenguaje y EditorConfig
pueden sobrescribirla. Los espacios quedan ocultos al inicio. `:set list!`
los alterna en la ventana actual. Tree-sitter Context está habilitado en
los buffers compatibles y admite `:TSContextToggle`.

| Atajos | Acción |
| --- | --- |
| Espacio h / j / k / l | Enfocar izquierda / abajo / arriba / derecha |
| Espacio x / y | División vertical / horizontal |
| Espacio Enter | Abrir otra vista del mismo buffer a la derecha y enfocarla |
| Espacio Supr | Cerrar la ventana activa sin forzar el cierre |
| Espacio w | Redimensionar con h / j / k / l, Esc sale del modo |
| Espacio bn / bd / fb | Crear, cerrar y buscar buffers |
| Espacio coma / punto | Buffer anterior / siguiente |
| `[m` / `]m` | Unidad o función anterior / siguiente |
| `[b` / `]b` | Bloque anterior / siguiente |
| Espacio cdx / cdb / cdq / cdl | Trouble para proyecto, buffer, quickfix y lista local |
| Espacio cm | Alternar el renderizado de Markdown |
| Espacio sr / ss / sl / sd | Restaurar proyecto, seleccionar sesión, restaurar la última o detener el guardado |

Ctrl+S guarda y `:terminal` abre la terminal nativa. Usa la tecla que Neovim
identifica como `<Del>` para cerrar ventanas. `:bdelete` puede cerrar las
vistas del buffer eliminado. Persistence guarda el diseño y los archivos de
la sesión, según las opciones de Neovim. Los procesos en ejecución se
gestionan por separado.

Las consultas HDL permiten navegar por módulos, entidades, arquitecturas,
funciones, tareas, bloques procedurales y `generate` reconocidos por el
parser. Los movimientos dependen de las capturas de cada gramática. Fuera
de los lenguajes configurados se conservan los movimientos nativos.

Which-key muestra **Depurar** en C, C++, Objective-C, Objective-C++,
ensamblador y Python. F5, F9, F10, F11 y F12 conservan las acciones de DAP.
Durante una sesión activa esas teclas siguen disponibles desde otro buffer.
`:DapTerminate` permite terminar la sesión desde cualquier buffer.

El grupo **Typst** aparece en buffers Typst. Espacio t p alterna la vista previa local en Zen,
Espacio t b guarda y compila el PDF y Espacio t s detiene la vista previa.
Espacio c f formatea mediante el Typstyle integrado en Tinymist.
LuaSnip ofrece `tyeq`, `tytable` y `tycode`. El compilador CLI, Tinymist
y Websocat se gestionan mediante C4.

Core incorpora Iosevka, Iosevka Aile e Iosevka Etoile 34.9.2 en
colecciones TTC oficiales verificadas mediante C4. Fontconfig las descubre
en `${XDG_DATA_HOME:-$HOME/.local/share}/fonts`. La instalación conserva
las familias externas que ya ofrecen los estilos necesarios y la fuente
Nerd Font del editor y de la terminal. Para aplicar las familias a un
documento personal:

```typst
#set text(font: "Iosevka Aile")
#show raw: set text(font: "Iosevka")
```

Iosevka Etoile queda disponible como alternativa.

## EDA y proyectos ASIC

`dotfiles eda` ejecuta herramientas del proveedor aislado. Copia
[`config/eda/asic`](config/eda/asic) a `ASIC/` en tu proyecto cuando ese
directorio esté libre. Ajusta `rtl_files.txt`, `TOP`, `TB_TOP`, `SIM_TB`
y la configuración SBY a tus fuentes.

```bash
make -C ASIC check TECHNOLOGY=gf180
make -C ASIC check TECHNOLOGY=sky130
```

El flujo lógico cubre lint, simulación, formal, síntesis y verificación de
netlists. Los objetivos físicos completos siguen sujetos a los gates de
OpenROAD y signoff. Cada ejecución escribe una salida nueva.
`make clean RUN=<id>` archiva la ejecución gestionada y conserva sus datos.
`make gui RUN=<id> VIEW=<archivo>` abre una salida explícita en GTKWave o
KLayout. Las funciones STM32 de Zsh siguen disponibles. Su selección
histórica se conserva para su rama independiente.

## Organización

`bin/` reúne las entradas, `lib/` la lógica compartida, `setup/` los
contratos de instalación y `config/` las configuraciones activas. Los
catálogos de artefactos y revisiones documentan los proveedores y pines
que el instalador verifica. El manifiesto de módulos selecciona una
rutina compartida de APT, C4 o ambas, o un script para las instalaciones
especializadas. Los manifiestos de enlaces declaran una fila por destino.
Neovim separa el arranque (`lua/core`), las especificaciones de plugins
(`lua/plugins`), los lenguajes (`lua/languages`), las herramientas
(`lua/tools`) y las utilidades (`lua/utils`).
