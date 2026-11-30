# Línea A — Core Installation Release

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

## Migración de Workstation desde v1.0.0

Ejecutar como usuario normal, solo cuando se apruebe aplicar la entrega.
Cerrar Neovim, Code y procesos que modifiquen configuraciones; no ejecutar
otro instalador simultáneo. Mantener el clon activo en su ruta actual.
No ejecutar el updater antiguo. Si el clon no existe, seguir la sección
de instalación limpia. Si algún paso falla, detenerse antes del siguiente.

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

### 2. Avance Git explícito y sin reescribir historial

El tag v1.0.0 corresponde a 5549df1c51ae9f38a702b5b82e97d9e4306ab939.
Comprobar que es antecesor de la entrega y que el commit local actual
también lo es. Sustituir el valor de EXPECTED por el SHA completo
publicado en el informe de entrega, no por un nombre móvil.

```bash
cd "$HOME/.dotfiles"
git fetch --no-tags origin refs/heads/dev:refs/remotes/origin/dev
EXPECTED='<SHA COMPLETO DE LA ENTREGA>'
test "$(git rev-parse origin/dev)" = "$EXPECTED"
git merge-base --is-ancestor HEAD "$EXPECTED"
git merge-base --is-ancestor 5549df1c51ae9f38a702b5b82e97d9e4306ab939 "$EXPECTED"
test -z "$(git status --porcelain)"
```

Ejecutar cada comprobación anterior con resultado satisfactorio antes
de avanzar. Si origin/dev ya tiene una revisión posterior, revisar el
nuevo candidato; no aplicar una revisión distinta por omisión.

Si ya se usa dev, continuar con el fast-forward. Si se usa main o un
tag, conservarlos: crear dev local si no existe, o entrar en dev solo
si su revisión es también antecesora de EXPECTED. No modificar main.
Si el clon se hizo con --single-branch para otra rama, inspeccionar
`git config --get-all remote.origin.fetch`; solo si no incluye dev,
agregar su seguimiento local con `git remote set-branches --add origin dev`
después de verificar origen y SHA.

```bash
# Solo si dev local no existe:
git switch -c dev --track origin/dev
# O, si ya existe y no estás en dev:
# git merge-base --is-ancestor dev "$EXPECTED"
# git switch dev

# Una vez en dev:
git merge --ff-only "$EXPECTED"
git rev-parse HEAD
git status --short --branch
git branch -vv
```

Comprobar HEAD=EXPECTED, árbol limpio y upstream origin/dev antes de
usar update en el futuro. No cambiar automáticamente un upstream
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

La primera y segunda instalación deben terminar correctamente y conservar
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

## Instalación limpia

Solo si no existe el clon ni una instalación activa:

```bash
git clone --branch dev --single-branch https://github.com/Sudo-Guts/Dotfiles.git "$HOME/.dotfiles"
cd "$HOME/.dotfiles"
git rev-parse HEAD
bash bin/dotfiles plan
```

Comprobar el SHA publicado y seguir el paso 3. Si el destino existe,
usar migración o revisar el conflicto, nunca clonar encima.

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
