# Línea A — Core Installation Release

> Registro histórico. La plataforma vigente y los pasos de instalación se
> describen en [PLATFORM.md](PLATFORM.md).

Base autorizada: 8c8f0dee648b545194a812630d9749e4d4a22d6e, rama dev.
Plataforma principal: Ubuntu 24.04 LTS Noble x86_64. No se concede una
certificación de instalación integral real ni de signoff físico.

## Contrato de la entrega

| Selección | Componente | Comportamiento |
| --- | --- | --- |
| Core obligatorio | Desarrollo, HDL, OSS CAD Suite, ambos PDK Open PDKs, KLayout Python, Magic, KLayout, Netgen | Install/update y doctor requieren su instalación; C3/C4 y las versiones permanecen. |
| Diferido | OpenROAD/OpenSTA | No se descarga ni ejecuta automáticamente. Detectar un binario en PATH no aprueba un proveedor. |
| Diferido | vlsi-signoff | No se certifican placement, CTS, routing, STA, DRC, LVS ni GDSII. |
| Experimental | ORFS | Fuera de la selección; se conservan fuente fijada, scripts y copias previas, sin borrarlas ni actualizarlas. |
| Opcional | AVR, RISC-V, Docker, Apache, SSH | Misma selección persistente, sin nuevos flags. |
| Desktop | GNOME | Fuera de Core, sin cambios gráficos. |

El estado schema=4 no cambia. `applied_commit` describe la revisión de
Core efectivamente aplicada, no la validación física. El instalador solo
marca aplicado tras el doctor satisfactorio de todos los módulos
seleccionados. `plan` es de solo lectura; imprime requisitos, recibos,
proveedores y los estados DIFERIDO, PENDIENTE DE VALIDACION y EXPERIMENTAL.
`doctor` no falla por esas capacidades, pero cualquier fallo de un requisito
Core sigue siendo error. Ambos gates físicos continúan pending. La CLI
EDA OpenROAD/STA y las etapas físicas productivas de ASIC siguen rechazadas.
No se introducen `--with-vlsi`, `--with-openroad` ni opciones equivalentes.

Ubuntu Noble continúa siendo el objetivo; Arch conserva el bloqueo GHDL
y Bookworm la incompatibilidad conocida de Tree-sitter. El wheel fijado
exige CPython 3.12 x86_64. No cambiar glibc, sandbox ni políticas APT para
satisfacer los requisitos. No se instalan extensiones nuevas ni se cambia
el catálogo de versiones. La configuración Neovim conserva su diseño: se
corrige únicamente la adquisición explícita del registro Mason y se desactiva
la caché de bytecode de Lazy que fallaba con rutas C4 largas.

## Instalación única de Workstation

La instalación definitiva parte del repositorio existente `~/.dotfiles`
en v1.0.0. Se conserva su ruta, historial, configuraciones, enlaces,
respaldos y estado. No crear clones hermanos, worktrees, HOME alternativos
ni laboratorios como reemplazo permanente. Una copia de respaldo no es
una segunda instalación y no se ejecutan instaladores desde ella.

| Recurso | Ubicación / proveedor |
| --- | --- |
| Repositorio, configuración y scripts | `~/.dotfiles` existente |
| Enlaces de configuración | `${XDG_CONFIG_HOME:-$HOME/.config}` y `~/.zshrc` |
| Estado, inventario Mason e índice C3 | `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/` |
| Datos del editor, plugins, Mason y fuentes | `${XDG_DATA_HOME:-$HOME/.local/share}` |
| Cachés | `${XDG_CACHE_HOME:-$HOME/.cache}` |
| Artefactos administrados C4 | `~/.local/opt/dotfiles-artifacts`, activadores en `~/.local/bin` cuando corresponda |
| Paquetes nativos de Noble | APT/dpkg; no duplicarlos en una instalación paralela |
| OSS CAD Suite, ambos PDK y KLayout Python | Artefactos C4 fijados, dentro de la misma raíz administrada |

Los límites de propiedad, la validación ABI y los recibos C3/C4 no cambian.
Un proveedor anterior compatible puede conservarse según el contrato
existente; no inventar recibos ni reclamar propiedad de archivos ajenos.
Los directorios de proyectos HDL/ASIC no forman parte de la instalación
y no se trasladan por la migración.

## Migración de Workstation desde v1.0.0

Ejecutar como usuario normal, solo cuando se apruebe aplicar la entrega.
Cerrar Neovim, Code y procesos que modifiquen configuraciones; no ejecutar
otro instalador simultáneo. Mantener el clon activo en su ruta actual.
No ejecutar el updater antiguo. Si el clon existente no es accesible,
detenerse y recuperar su ruta; no sustituirlo por un clon nuevo.
Si algún paso falla, detenerse antes del siguiente.

### 1. Diagnóstico y copia privada

```bash
cd "$HOME/.dotfiles"
git status --short --branch
git remote -v
git rev-parse HEAD
git branch -vv
. /etc/os-release
printf '%s %s %s\n' "$ID" "$VERSION_ID" "$(uname -m)"
python3 --version
df -h "$HOME"
printf 'XDG_CONFIG_HOME=%s\nXDG_DATA_HOME=%s\nXDG_STATE_HOME=%s\nXDG_CACHE_HOME=%s\n' \
  "${XDG_CONFIG_HOME:-$HOME/.config}" "${XDG_DATA_HOME:-$HOME/.local/share}" \
  "${XDG_STATE_HOME:-$HOME/.local/state}" "${XDG_CACHE_HOME:-$HOME/.cache}"
state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/install.state"
if [ -f "$state" ]; then
  sha256sum "$state"
  grep -E '^(schema|applied_commit|pending_commit|riscv|docker|gnome|apache|ssh|avr|stm32)=' "$state"
fi
```

Confirmar Ubuntu 24.04, x86_64, CPython 3.12, origen
https://github.com/Sudo-Guts/Dotfiles.git y árbol completamente limpio,
incluidos archivos no rastreados. Si hay cambios locales, divergencia o
revisión desconocida, no continuar ni usar stash/reset automáticamente.
Confirmar espacio para los artefactos y sus temporales según plan.

Antes de avanzar Git, obtener una copia verificable externa de las
configuraciones, enlaces y respaldos hermanos, del estado XDG
`dotfiles/` (incluido el índice C3) y del clon, incluyendo cambios/ramas
locales, los repositorios Zsh y sus plugins, configuraciones Git e
instalaciones anteriores. Incluir los directorios XDG efectivos y ZSH/
ZSH_CUSTOM si son distintos de HOME. Usar el procedimiento de respaldo de
Workstation, sin publicar datos ni credenciales. No basta un snapshot
de root si HOME está en otro subvolumen. No es necesario eliminar datos
ni restaurar el respaldo para una actualización normal.

La copia debe incluir, como mínimo comprobable:

- El directorio completo `~/.dotfiles`, incluida su carpeta `.git` y
  los archivos locales, incluso ignorados.
- Los destinos XDG vigentes, `~/.zshrc`, `~/.local/bin`, los árboles
  anteriores del instalador (p. ej. `~/.local/opt`, `~/.local/kitty.app`)
  y cualquier ubicación de herramientas declarada por el usuario.
- El directorio de estado completo (no solamente install.state),
  todos los `*.backup.*` hermanos de destinos administrados,
  repositorios Zsh y configuración Git vigente (incluidos includes).
- Los datos de usuario de las aplicaciones. Preservar enlaces como enlaces
  y copiar también sus destinos reales si están fuera del respaldo.

Verificar que el respaldo es legible, que los enlaces y metadatos están
presentes y que el SHA-256 del estado copiado coincide con el original.
No compartir el contenido de los respaldos; pueden contener datos privados.
Registrar la rama, SHA y rutas XDG en una nota privada de recuperación.
No basta guardar un nuevo install.state ni un respaldo exclusivo de root.


### 2. Avance Git explícito y sin reescribir historial

El tag v1.0.0 corresponde a 5549df1c51ae9f38a702b5b82e97d9e4306ab939.
Comprobar que es antecesor de la entrega y que el commit local actual
también lo es. Sustituir el valor de EXPECTED por el SHA completo
publicado en el informe de entrega, no por un nombre móvil.

```bash
(
  set -e
  cd "$HOME/.dotfiles"
  EXPECTED='<SHA COMPLETO DE LA ENTREGA>'
  test "$(git rev-parse --show-toplevel)" = "$(pwd -P)"
  origin="$(git remote get-url origin)"
  test "$origin" = https://github.com/Sudo-Guts/Dotfiles.git ||
    test "$origin" = https://github.com/Sudo-Guts/Dotfiles
  dirty="$(git status --porcelain=v1 --untracked-files=all)"
  test -z "$dirty"
  git fetch --no-tags origin refs/heads/dev:refs/remotes/origin/dev
  test "$(git rev-parse origin/dev)" = "$EXPECTED"
  git merge-base --is-ancestor HEAD "$EXPECTED"
  git merge-base --is-ancestor 5549df1c51ae9f38a702b5b82e97d9e4306ab939 "$EXPECTED"
  if git show-ref --verify --quiet refs/heads/dev; then
    git merge-base --is-ancestor dev "$EXPECTED"
  fi
  printf 'Revision candidata verificada: %s\n' "$EXPECTED"
)
```

Ejecutar el bloque anterior completo en Bash y avanzar solo si termina
con código 0. Se comprueba el origen HTTPS indicado; si se usa un origen
SSH u otro alias legítimo, verificarlo y adaptar únicamente esa comprobación
de manera explícita. Si origin/dev ya tiene una revisión posterior, revisar el
nuevo candidato; no aplicar una revisión distinta por omisión.

Si ya se usa dev, continuar con el fast-forward. Si se usa main o un
tag, conservarlos: crear dev local si no existe, o entrar en dev solo
si su revisión es también antecesora de EXPECTED. No modificar main.
Si el clon se hizo con --single-branch para otra rama, inspeccionar
`git config --get-all remote.origin.fetch`; solo si no incluye dev,
agregar su seguimiento local con `git remote set-branches --add origin dev`
después de verificar origen y SHA.

```bash
(
  set -e
  cd "$HOME/.dotfiles"
  EXPECTED='<SHA COMPLETO DE LA ENTREGA>'
  test "$(git rev-parse origin/dev)" = "$EXPECTED"
  dirty="$(git status --porcelain=v1 --untracked-files=all)"
  test -z "$dirty"
  git merge-base --is-ancestor HEAD "$EXPECTED"
  if git show-ref --verify --quiet refs/heads/dev; then
    git merge-base --is-ancestor dev "$EXPECTED"
    upstream="$(git for-each-ref --format='%(upstream:short)' refs/heads/dev)"
    test -z "$upstream" || test "$upstream" = origin/dev
    git switch --no-overwrite-ignore dev
  else
    git switch --no-overwrite-ignore -c dev --track origin/dev
  fi
  git merge --ff-only --no-overwrite-ignore "$EXPECTED"
  test "$(git rev-parse HEAD)" = "$EXPECTED"
  dirty="$(git status --porcelain=v1 --untracked-files=all)"
  test -z "$dirty"
  git status --short --branch
  git branch -vv
)
```

Comprobar HEAD=EXPECTED, árbol limpio y upstream origin/dev antes de
usar update en el futuro. No usar --force ni sobrescribir archivos ignorados.
Los enlaces compatibles deben seguir resolviendo al mismo repositorio;
no volver a enlazar manualmente. No cambiar automáticamente un upstream
distinto. Si dev no tiene upstream, se puede configurar expresamente
`git branch --set-upstream-to=origin/dev dev` tras verificar el origen.

### 3. Planificar, instalar y comprobar

```bash
apt-cache policy python3 python3-venv nodejs npm ghdl iverilog gtkwave \
  zstd magic klayout netgen-lvs tmux btop
bash bin/dotfiles plan
bash bin/dotfiles backups
```

`plan` debe terminar con código 0 y los tres avisos de capacidades
físicas/experimentales. Esto no valida todos los candidatos APT ni
las dependencias transitivas. Resolver los bloqueos restantes con
Workstation, sin cambiar glibc ni introducir proveedores no aprobados.
Inspeccionar las selecciones persistentes; Apache, SSH y Docker
pueden instalar/configurar servicios si fueron elegidos antes. No añadir
flags si no se desean más módulos; omitirlos conserva la elección.
Revisar repositorios Zsh modificados o antiguos, permisos y conflictos
de destinos. Si el pin Zsh no es un avance del checkout existente,
conservar el repositorio y detenerse; no forzar checkout ni borrar su historial.
`--migrate-state` no es necesario para un estado válido de v1.0.0 en este historial. No usarlo para eludir un conflicto.

Si la preparación de Mason indica que el registro local es distinto o
incompleto, no cambiar su SHA ni borrarlo. Inspeccionar antes de decidir:

```bash
registry="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/mason/registries/github/mason-org/mason-registry"
test ! -L "$registry"
if [ -f "$registry/info.json" ]; then
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("version"))' "$registry/info.json"
fi
if [ -f "$registry/registry.json" ]; then sha256sum "$registry/registry.json"; fi
```

La etiqueta esperada es 2026-11-29-worst-zephyr y el hash JSON
`805c49e30741e215913ee4b3d8c7c2a858f19b5131e4571155802e56449f2e89`.
Si se confirma que es un cache histórico de v1.0.0, y se autorizó su
migración, cerrar Neovim y preservar solo ese directorio en un respaldo
privado, sin tocar los paquetes o sus recibos:

```bash
test -d "$registry" && test ! -L "$registry" && test -O "$registry" && \
  mason_backup=$(mktemp -d "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/.mason-registry-backup.XXXXXXXX") && \
  mv -T -- "$registry" "$mason_backup/registry" && \
  printf 'Registro anterior conservado en %s\n' "$mason_backup/registry"
```

No ejecutar el movimiento si la comprobación anterior falla o se sospecha
corrupción inesperada; conservar y diagnosticar. El instalador explícito
obtendrá el registro fijado si está ausente y verificará antes de instalar.
Esto no altera los pins ni las descargas al iniciar el editor.

Solo tras revisar plan y autorizar los efectos de install:

```bash
bash bin/dotfiles install
bash bin/dotfiles doctor
bash bin/dotfiles install
bash bin/dotfiles doctor
bash bin/dotfiles check --nvim
```

La segunda ejecución es únicamente la comprobación inicial de idempotencia,
no una reinstalación desde cero. Ambas deben terminar correctamente y conservar
el estado, las preferencias gráficas y las selecciones. No ejecutar con sudo;
el instalador solicita privilegios solo al gestionar paquetes/servicios.
No lanzar update como sustituto de la migración anterior. Tras la instalación,
abrir nueva terminal, comprobar versiones y probar las herramientas y el
editor con un proyecto pequeño. No es necesario invocar signoff ni ejecutar
OpenROAD para dar por aplicada esta revisión de Core.

La reinstalación debe reutilizar activos C4 compatibles, plugins en su
revisión, herramientas ya disponibles y paquetes nativos instalados.
Una instalación interrumpida deja el commit pendiente y no equivale a
éxito. Conservar el log, resolver el error, volver a ejecutar plan y
reintentar install de la misma revisión. Para un conflicto de recuperación,
consultar `bash bin/dotfiles backups`, inspeccionar el ID y
`bash bin/dotfiles restore <id> --dry-run` antes de restaurar.
No borrar install.state, caches ajenas ni respaldos, no hacer reset de Git.
La recuperación C3 es por objeto, no revierte APT ni todo Workstation.

## Integración posterior (misma instalación)

Tras confirmar Core en Workstation, las siguientes entregas se incorporarán
por revisión aprobada de `dev` sobre `~/.dotfiles`. OpenROAD/OpenSTA y el
flujo físico usarán los proveedores verificados y el catálogo/estado C3-C4
existente. No se habilitarán sus gates hasta contar con evidencia de cada
capacidad. Open PDKs sigue siendo la única referencia tecnológica; ambos
PDK actualmente administrados se conservan y reutilizan. Los scripts del
laboratorio son auxiliares descartables de validación, no un proveedor
permanente de Core.

La incorporación futura debe planificarse como actualización incremental:
reutilizar paquetes, recibos, configuraciones y artefactos compatibles;
instalar únicamente lo que falte o sea necesario reconciliar. No borrar
estado, reinstalar toda la base, crear otra raíz EDA ni exportar
globalmente PATH/LD_LIBRARY_PATH/PDK_ROOT. No ejecutar todavía dicha
integración: su proveedor y validación serán una intervención posterior.

La Línea B (Desktop) seguirá el mismo repositorio y ruta XDG; se integrará
como capacidad explícita e independiente de Core cuando se apruebe.
No iniciar cambios de sesión, GNOME o ricing como parte de esta migración.

## Instalación limpia (solo para equipos sin instalación previa)

Esta sección no aplica a Workstation actual. Solo si no existe el clon ni
una instalación activa en otro equipo:

```bash
git clone --branch dev --single-branch https://github.com/Sudo-Guts/Dotfiles.git "$HOME/.dotfiles"
cd "$HOME/.dotfiles"
git rev-parse HEAD
bash bin/dotfiles plan
```

Comprobar el SHA publicado y seguir el paso 3. Si el destino existe,
usar la migración in situ o revisar el conflicto, nunca clonar encima.

## Alcance de las evidencias

En Debian 13 x86_64, con rutas HOME/XDG temporales (sin instalaciones
administrativas):

- Regresión Python: 187 casos satisfactorios y 1 omitido (clang-format),
  sin duplicar los casos reejecutados. Incluye 37 de plataforma, 20 de
  instalación/actualización (19 de la suite y 1 nuevo específico), 16 de
  recuperación, APT/Pacman, archivo C4, EDA, ASIC y laboratorio. Las
  suites shell de estado, CLI, enlaces y GNOME, ShellCheck 0.11.0 y
  sintaxis Bash/Zsh/Lua pasaron; las dos pruebas Lua de Mason pasaron.
  Los casos negativos mantienen ambos gates, rechazan un gate inválido
  y dejan el commit pendiente ante un PDK o verificador Core ausente.
- Migración simulada desde el commit real de v1.0.0: enlaces instalados
  con su código histórico, estado schema=4 con riscv, ssh, avr, stm32
  y gnome histórico. Plan sin cambios y 0 bloqueos en Noble simulado;
  install y repetición con proveedores simulados conservaron enlaces,
  selecciones y estado aplicado, sin gestiones de paquetes ni red.
- Se comprobaron de nuevo ambos payloads PDK 2026.11.20 existentes:
  huellas C4 verificadas y vistas obligatorias presentes.
- Neovim 0.12.5 y Tree-sitter CLI 0.27.0: adquisición, activación C4
  y segunda ejecución real sin descarga. Los 40 plugins se restauraron
  en commits exactos, registro Mason con etiqueta y SHA-256 exactos,
  10/10 paquetes Mason con recibos coincidentes y 7/7 parsers
  esenciales con sus revisiones. El segundo nvim-tools conservó la
  instalación y el mismo inventario. No se cambiaron versiones. Mason
  informó timeout al descargar esquemas auxiliares de Lua LS, pero
  el paquete se instaló y su conexión LSP se validó; no se certifican
  esos esquemas ni las dependencias transitivas.
- Integración Neovim real: 10 casos satisfactorios (carga, Python,
  Verilog, SystemVerilog, VHDL, Lua, shell, formato, commit y terminal).
  Los cuatro casos C/C++ fallaron por ausencia de clangd y
  clang-format en el ejecutor. DAP no se ejecutó; no se repitió
  el bloqueo ptrace anterior. Queda comprobarlos en Noble, junto con
  Kitty/Code/Zen GUI, paquetes nativos y opcionales reales.

El laboratorio, el catálogo y la plantilla experimental se conservan.
La evidencia funcional anterior de HDL, OSS CAD Suite y ambos PDK se
documenta en [CORE_COMPLETION.md](CORE_COMPLETION.md). La ejecución de
OpenROAD/OpenSTA, Magic y Netgen, la validación física GF180 C y SKY130A
HD y la instalación real completa de Noble siguen a cargo de la prueba
externa. No se repiten las compilaciones/aislamientos bloqueados.
KLayout Python ya tuvo una lectura de geometrías real; no certifica DRC
o LVS. No hay modificación de Workstation, Desktop, ricing ni integración VLSI
en Neovim. Las dos correcciones de preparación del editor no modifican
pins, configuraciones de lenguajes ni atajos. Las versiones y
verificaciones existentes se mantienen.
